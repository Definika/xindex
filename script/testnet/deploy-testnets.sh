#!/usr/bin/env bash
# Deploys this build of Xindex on Sepolia or Base Sepolia, owned by the deployer key, and lists the tokens.
#
# Run from the repository root (the worktree on feat/quoted-rebalance):
#   bash script/testnet/deploy-testnets.sh all            # Sepolia, then Base Sepolia, one password prompt
#   bash script/testnet/deploy-testnets.sh sepolia        # or one chain
#   bash script/testnet/deploy-testnets.sh base-sepolia
#
# Base Sepolia's gas: when the deployer holds under 0.07 ETH there, 0.1 ETH is bridged from its Sepolia balance through
# Base's standard bridge and the script waits for it (a few minutes).
#
# Base Sepolia: builds the test market first (tokens, pools, liquidity), then deploys.
# Sepolia: reuses the test market already there (tUSDC, tUSDT, tWBTC, tLINK, tUNI and their pools).
# Then on both: DeployWeighted, the listings (in force at once), the approved creators, and OpenCreator, which the
# owner approves so that any wallet creates through it (script/testnet/OpenCreator.sol): a test network's creation is
# open to all, a mainnet's to the wallets the owner approves alone.
#
# REHEARSAL=1 RPC_URL=http://127.0.0.1:<port> runs it against an anvil fork, the deployer unlocked.
# RESUME_CHAINS="sepolia" (or base-sepolia, or both) skips the market, the deployment and the listings on those chains,
# reading them from the latest broadcast record, and runs what follows: for a run cut short after its listings.
set -euo pipefail

CHAIN=${1:?usage: deploy-testnets.sh all|sepolia|base-sepolia}
DEPLOYER=0x82cf2fdb2ccdf463f90379568a2483cd6e732053
GUARDIAN=0x8cef9aAa300aA0A1EA5A0D8593EFc9ADED7B55a1
KEYSTORE="$HOME/.foundry/keystores/sepolia-deployer-2"
SEPOLIA_RPC=https://ethereum-sepolia-rpc.publicnode.com
# Base's L1StandardBridge on Sepolia: its portal 0x49f53e41452C74589E85cA1677426Ba426459e85 serves chain 84532.
BASE_BRIDGE=0xfd0Bf71F60660E2f608ed56e1659C450eB113120

ask_password() {
  XINDEX_PWFILE=$(mktemp)
  chmod 600 "$XINDEX_PWFILE"
  trap 'rm -f "$XINDEX_PWFILE"' EXIT
  read -rs -p "Keystore password for sepolia-deployer-2: " PW
  echo
  printf '%s' "$PW" > "$XINDEX_PWFILE"
  unset PW
  export XINDEX_PWFILE
}

# Sends a transaction until `check`, a command, holds. The chain's state decides, not the node's answer: a public RPC
# balances over nodes that lag a block and refuse what another node already took ("nonce too low", or, for a delegated
# account, "in-flight transaction limit reached"), so a refusal can come back for a transaction that lands.
send_until() {
  local check=$1 out
  shift
  for _ in 1 2 3 4 5; do
    eval "$check" && return 0
    out=$(cast send "$@" 2>&1) || echo "  the node answered: $(echo "$out" | tail -1); reading the chain"
    for _ in $(seq 1 20); do
      eval "$check" && return 0
      sleep 6
    done
  done
  eval "$check"
}

if [ "$CHAIN" = all ]; then
  [ "${REHEARSAL:-}" = 1 ] || ask_password
  bash "$0" sepolia
  bash "$0" base-sepolia
  exit 0
fi
# The deployer and the three signers of the Sepolia test Safe create indexes.
CREATORS=(0x82cf2fdb2ccdf463f90379568a2483cd6e732053 0x04d2BfB35a3df0FeEAfb238262881CF33C7676D3
  0x8F20709e988e7976c4Fc5114c8A81a3318F8dE71 0xF6977857aFc5e8f05279745dFF87295e45449722)

case "$CHAIN" in
  sepolia)
    CHAIN_ID=11155111
    RPC=${RPC_URL:-https://ethereum-sepolia-rpc.publicnode.com}
    ROUTER=0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b
    WETH=0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14
    # Glamsterdam (EIP-8037) prices creation above Foundry's simulation; the deployer is an EIP-7702 account.
    EXTRA=(--slow --gas-estimate-multiplier 900)
    ;;
  base-sepolia)
    CHAIN_ID=84532
    RPC=${RPC_URL:-https://sepolia.base.org}
    ROUTER=0x492E6456D9528771018DeB9E87ef7750EF184104
    WETH=0x4200000000000000000000000000000000000006
    EXTRA=(--slow)
    ;;
  *) echo "unknown chain: $CHAIN" >&2; exit 1 ;;
esac

[ "$(cast chain-id --rpc-url "$RPC")" = "$CHAIN_ID" ] || { echo "$RPC is not chain $CHAIN_ID" >&2; exit 1; }
[ -f script/DeployWeighted.s.sol ] || { echo "run from the repository root" >&2; exit 1; }

if [ "${REHEARSAL:-}" = 1 ]; then
  AUTH=(--unlocked --sender "$DEPLOYER")
  CAUTH=(--unlocked --from "$DEPLOYER")
else
  [ -n "${XINDEX_PWFILE:-}" ] || ask_password
  PWFILE=$XINDEX_PWFILE
  ADDR=$(cast wallet address --keystore "$KEYSTORE" --password-file "$PWFILE")
  [ "$(echo "$ADDR" | tr 'A-F' 'a-f')" = "$DEPLOYER" ] || { echo "keystore is $ADDR, not $DEPLOYER" >&2; exit 1; }
  AUTH=(--keystore "$KEYSTORE" --password-file "$PWFILE" --sender "$DEPLOYER")
  CAUTH=(--keystore "$KEYSTORE" --password-file "$PWFILE")
fi

if [ "$CHAIN" = base-sepolia ] && [ "${REHEARSAL:-}" != 1 ]; then
  NEED=70000000000000000
  BAL=$(cast balance "$DEPLOYER" --rpc-url "$RPC")
  if [ "$BAL" -lt "$NEED" ]; then
    echo "== 0. Bridging 0.1 ETH from Sepolia to Base Sepolia"
    # The deposit counts once the deployer's Sepolia balance has fallen by the 0.1 ETH it sends.
    L1_BEFORE=$(cast balance "$DEPLOYER" --rpc-url "$SEPOLIA_RPC")
    L1_AFTER=$((L1_BEFORE - 100000000000000000))
    send_until '[ "$(cast balance "$DEPLOYER" --rpc-url "$SEPOLIA_RPC")" -le "$L1_AFTER" ]' \
      "$BASE_BRIDGE" "depositETHTo(address,uint32,bytes)" "$DEPLOYER" 200000 0x --value 0.1ether \
      --rpc-url "$SEPOLIA_RPC" "${CAUTH[@]}" || { echo "the deposit did not land on Sepolia" >&2; exit 1; }
    for _ in $(seq 1 90); do
      sleep 10
      BAL=$(cast balance "$DEPLOYER" --rpc-url "$RPC")
      [ "$BAL" -ge "$NEED" ] && break
    done
    [ "$BAL" -ge "$NEED" ] || { echo "the deposit has not arrived in 15 minutes: run base-sepolia again later" >&2; exit 1; }
  fi
fi
echo "Deployer balance on $CHAIN: $(cast balance "$DEPLOYER" --rpc-url "$RPC" --ether) ETH"

# The value a script's run() returned, by name, from its latest broadcast record.
returned() {
  python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))['returns'][sys.argv[2]]['value'])" \
    "broadcast/$1/$CHAIN_ID/run-latest.json" "$2"
}

RESUME=false
case " ${RESUME_CHAINS:-} " in *" $CHAIN "*) RESUME=true ;; esac
OUT="${OUT_DIR:-deployments}/$CHAIN.json"
# A field of this chain's existing record, or nothing.
recorded() { [ -f "$OUT" ] && python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$OUT" "$1"; }
# The build deployed: this commit, or on a resumed run the one the record already names.
COMMIT=$(git rev-parse --short HEAD)
if [ "$RESUME" = true ] && [ -n "$(recorded commit)" ]; then COMMIT=$(recorded commit); fi

if [ "$RESUME" = true ]; then
  echo "== 1-4. Resuming: the market, the deployment and the listings of the latest broadcast"
  FACTORY=$(returned DeployWeighted.s.sol factory)
  ZAP=$(returned DeployWeighted.s.sol zap)
  BUILDER=$(returned DeployWeighted.s.sol builder)
  REQUESTS=$(returned DeployWeighted.s.sol requests)
  [ "$(cast codesize "$FACTORY" --rpc-url "$RPC")" -gt 0 ] || { echo "no factory at $FACTORY on $CHAIN" >&2; exit 1; }
  USDC=$(cast call "$ZAP" "USDC()(address)" --rpc-url "$RPC")
  USDT=$(cast call "$ZAP" "USDT()(address)" --rpc-url "$RPC")
  WHITELIST=$(cast call "$FACTORY" "whitelistedTokens()(address[])" --rpc-url "$RPC" | tr -d '[] ')
elif [ "$CHAIN" = base-sepolia ]; then
  echo "== 1. Test market: tokens and priced pools"
  MARKET_MODE=create forge script script/testnet/SetupTestMarket.s.sol --rpc-url "$RPC" "${AUTH[@]}" \
    --broadcast "${EXTRA[@]}"
  TOKENS=$(returned SetupTestMarket.s.sol tokens | tr -d '[] ')
  IFS=, read -r USDC USDT WBTC NVDA AAPL TSLA COIN <<< "$TOKENS"
  echo "== 2. Test market: liquidity (0.05 WETH in tUSDC's WETH pool, 100,000 tUSDC in each tUSDC pool)"
  MARKET_MODE=seed MARKET_TOKENS="$TOKENS" USD_POOL_WETH=50000000000000000 \
    forge script script/testnet/SetupTestMarket.s.sol --rpc-url "$RPC" "${AUTH[@]}" --broadcast "${EXTRA[@]}"
  WHITELIST="$WBTC,$WETH,$NVDA,$AAPL,$TSLA,$COIN"
else
  USDC=0xD1aF4223B129071f7a1a27ED367E4D72cd7cF8D3
  USDT=0x33780f7352fA32D4736449516066DF56C7DcF1c1
  WHITELIST="0x656C9999ad6092F813996C30a2dbe89Ff2F670A9,$WETH,0xC02F993785FC45cF48bF61c24DCbB11F9085A4E4,0xc34fE6c23897ae506368cF3acb0Db96d6D63Bf85"
fi

if [ "$RESUME" = false ]; then
  echo "== 3. WeightedMath, the factory and its hub implementation, the zap, the basket builder, MintRequests"
  OWNER=$DEPLOYER GUARDIAN=$GUARDIAN UNIVERSAL_ROUTER=$ROUTER USDC=$USDC USDT=$USDT \
    forge script script/DeployWeighted.s.sol --rpc-url "$RPC" "${AUTH[@]}" --broadcast "${EXTRA[@]}"
  FACTORY=$(returned DeployWeighted.s.sol factory)
  ZAP=$(returned DeployWeighted.s.sol zap)
  BUILDER=$(returned DeployWeighted.s.sol builder)
  REQUESTS=$(returned DeployWeighted.s.sol requests)

  echo "== 4. Listings, in force at once"
  V5_MODE=list V5_FACTORY=$FACTORY V5_WHITELIST="$WHITELIST" V5_LIST=all V5_USDC=$USDC V5_USDT=$USDT \
    forge script script/ConfigureWeighted.s.sol --rpc-url "$RPC" "${AUTH[@]}" --broadcast "${EXTRA[@]}"
fi

echo "== 5. Approved creators"
approved() { [ "$(cast call "$FACTORY" "isApprovedCreator(address)(bool)" "$1" --rpc-url "$RPC")" = true ]; }
for c in "${CREATORS[@]}"; do
  if approved "$c"; then
    echo "  $c: already approved"
    continue
  fi
  send_until "approved $c" "$FACTORY" "setApprovedCreator(address,bool)" "$c" true --rpc-url "$RPC" "${CAUTH[@]}" \
    || { echo "$c is not approved: run again with RESUME_CHAINS=$CHAIN" >&2; exit 1; }
done
# Read each back, giving a lagging node time to catch up; approving twice is harmless.
for c in "${CREATORS[@]}"; do
  ok=false
  for _ in 1 2 3 4 5 6; do
    if approved "$c"; then ok=true; break; fi
    sleep 5
  done
  echo "  $c: approved $ok"
  [ "$ok" = true ] || { echo "$c is not approved: run again with RESUME_CHAINS=$CHAIN" >&2; exit 1; }
done

echo "== 6. OpenCreator: any wallet creates through it"
OPEN=$(recorded openCreator)
same() { [ "$(echo "$1" | tr 'A-F' 'a-f')" = "$(echo "$2" | tr 'A-F' 'a-f')" ]; }
if [ -n "$OPEN" ] && same "$(cast call "$OPEN" "FACTORY()(address)" --rpc-url "$RPC" 2>/dev/null)" "$FACTORY"; then
  echo "  deployed at $OPEN"
else
  # Created at the deployer's next nonce; the chain's code there, not the node's answer, says it landed.
  OPEN=$(cast compute-address "$DEPLOYER" --nonce "$(cast nonce "$DEPLOYER" --rpc-url "$RPC")" | awk '{print $NF}')
  CODE="$(forge inspect script/testnet/OpenCreator.sol:OpenCreator bytecode)$(cast abi-encode "constructor(address)" "$FACTORY" | cut -c3-)"
  # cast's --create is a subcommand: the options go before it.
  send_until "[ \"\$(cast codesize $OPEN --rpc-url $RPC)\" -gt 0 ]" --rpc-url "$RPC" "${CAUTH[@]}" --create "$CODE" \
    || { echo "OpenCreator did not land at $OPEN: run again with RESUME_CHAINS=$CHAIN" >&2; exit 1; }
  echo "  deployed at $OPEN"
fi
if approved "$OPEN"; then
  echo "  already approved"
else
  send_until "approved $OPEN" "$FACTORY" "setApprovedCreator(address,bool)" "$OPEN" true --rpc-url "$RPC" "${CAUTH[@]}" \
    || { echo "OpenCreator is not approved: run again with RESUME_CHAINS=$CHAIN" >&2; exit 1; }
  echo "  approved"
fi

mkdir -p "$(dirname "$OUT")"
python3 -I - "$OUT" <<EOF
import json, sys
json.dump({
  "chain": "$CHAIN", "chainId": $CHAIN_ID, "commit": "$COMMIT",
  "factory": "$FACTORY", "zap": "$ZAP", "basketBuilder": "$BUILDER", "mintRequests": "$REQUESTS", "openCreator": "$OPEN",
  "owner": "$DEPLOYER", "guardian": "$GUARDIAN", "universalRouter": "$ROUTER", "weth": "$WETH",
  "usdc": "$USDC", "usdt": "$USDT", "components": "$WHITELIST".split(","),
}, open(sys.argv[1], "w"), indent=2)
EOF
echo "== Done. Addresses in $OUT. Listed: $(cast call "$FACTORY" "whitelistedTokens()(address[])" --rpc-url "$RPC")"
