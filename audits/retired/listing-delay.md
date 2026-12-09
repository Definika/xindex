# What went with the listing delay

2026-12-09. The owner lists a token at once (the owner's call of that day: asked which old rules are weak, "2 day
listing for example", then "Owner lists at once"). `WeightedIndexFactory.listToken(token)`, owner only, reads the
token's decimals and whitelists it in one call. It replaces `proposeListing`, `executeListing` and `cancelListing`,
the 2-day `LISTING_DELAY`, the 7-day window to execute a listing, the views `listingEta` and `listingPending`, the
events `ListingProposed` and `ListingCancelled`, and the errors `ListingPending`, `NoPendingListing`,
`ListingNotReady` and `ListingExpired`. `ConfigureWeighted` has a `list` mode in place of `propose` and `execute`.

Why the delay went: a listing reaches only indexes created after it, and only wallets the owner approved create one.
The owner approves a creator at once, so a compromised owner could already approve itself and create the moment a
listing executed; the 2 days held back nothing the approval did not already give it. The guardian's answer to a wrong
listing is now `delist`, which it holds as before, and which keeps every index created after it off the token.

This record lists the review ids whose mechanism is gone, with the test that went and the property, if any, that
survives. Do not restore a retired id's test against the new design; a property that matters here gets a new id from
a review of this surface.

## 1. Retired in full

The ids tested before the change, less those tested after it, are exactly these four.

| Id | What it fixed | The test that went | What survives |
|---|---|---|---|
| FR-03 | A listing proposal expires unexecuted after its window, and a new proposal restarts the public delay | `test_FR03_staleListingProposalsExpire` | Nothing: there is no proposal to expire |
| FR-05 | Executing a listing needs no role, and a listing the guardian cancelled stays cancelled | `test_FR05_executeWorksFromAnyAccountAndNeverReproposesACancelledListing` | A token the guardian delisted stays delisted until the operator names it in `V5_RELIST` (RT-06, `test_RT06_XA11_aVetoedOrDelistedTokenStaysOutUnlessNamed`) |
| RX-39 | `ConfigureWeighted` proposes an expired first listing again, but not a cancelled one | `test_RX39_anExpiredFirstListingIsProposedAgainButACancelledOneIsNot` | Nothing: no listing expires or is cancelled |
| XA-06 | `execute` runs only the listings that are due | `test_XA06_executeRunsOnlyWhatIsDue` | Nothing: there is no execute mode |

## 2. Retired in part, or re-targeted

| Id | What went | The test now |
|---|---|---|
| L-07 | The hostile listing's wait, and the guardian's cancel during it | `test_L07_theGuardianDelistsAHostileListing`: the guardian delists the token, and no index can then be created with it |
| FR-02 | The guardian's cancel of a listing the compromised owner proposed beside the guardian's removal | `test_FR02_guardianCannotBeSilencedWithoutAWeekOfNotice`: the guardian keeps its powers for `GUARDIAN_DELAY` and delists the token |
| XA-03 | A relisting's fresh proposal and delay | `test_XA03_relistingAlwaysTakesAFreshProposal`: a relisting is a fresh call of the owner's, nobody else can make it, and it reads the decimals anew |
| RT-06 | A cancelled listing not proposed again by a routine run | `test_RT06_XA11_aVetoedOrDelistedTokenStaysOutUnlessNamed`: a delisted token is not listed again unless named in `V5_RELIST`; `test_RT06_aFirstListingIsProposedOnlyWhenNamed` is unchanged in substance |
| CR-I33 | `test_CRI33_aListingIsPendingAtTheLastMomentItCanExecute`, the listing view's last second | `test_DA22_CRI25_CRI33_anUninitializedCloneDoesNothing` holds the rest of the id |
| DA-16 | The listing half: `listingPending(token)` beside `listingEta` | `test_DA16_guardianChangeExpires`: `guardianChangePending()` |
| HK-12 | Three of the factory's doors (`proposeListing`, `cancelListing`, `executeListing`) | `test_HK12_aStrangerOpensNoDoor` knocks on `listToken`, owner only |

The factory's own listing tests went with the functions they tested and carry no id
(`test_proposeListing...`, `test_executeListing...`, `test_cancelListing`); `test_listToken...` in
`test/WeightedIndexFactory.t.sol` take their place, with the mutants LT1 (no owner check) and LT2 (a listed token
listed again) in `test/mutants/mutants.json`.

## 3. What the guardian loses

Before, a wrong listing could be cancelled before any index could hold the token. Now the guardian delists it after
the fact: an approved creator who creates in the same block as the listing, or before the guardian acts, makes an
index that keeps the token, since no listing or delisting reaches an index that exists. That index is the creator's,
and holds only what those who buy it bring. The guardian's watch moves from `ListingProposed` to `TokenWhitelisted`
(`docs/deployment.md`, the runbook).
