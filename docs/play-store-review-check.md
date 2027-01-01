# What people ask of apps like Pickd (1 January 2027)

Read from the public Play Store pages (US store): 663 reviews of ten apps, 386 of them written reviews of 1 to 3 stars. Most come from Queue (439) and Matched (97), so they weigh heaviest. Counts below come from a word search of the 386, so they are rough and overlap. Pickd was compared by reading its code, not by using the other apps.

| Complaint | About | Pickd today |
|---|---|---|
| Crashes, freezes, slow, buggy | 112 | No crash in the 28 December phone test. Details page lag fixed in beta 6, not yet measured again |
| Cannot connect with partner or friend | 54 | Room code, no account. Tested with a phone and a laptop, not with two phones |
| Sign-up trouble, asks for too much | 41 | Works as a guest. No way to delete an account in the app |
| Streaming services wrong or missing | 32 | Services and country filter every card when switched on. Depends on TMDB data |
| Ads or paying | 30 | None |
| Same films again | 22 | Swiped, saved and watched titles are left out. In a room, each phone also hides what its own user has watched |
| Notification nagging | 19 | Sends none |
| No details or trailer on the card | 13 | Hold to peek, details page, trailer |
| Weak filters | 12 | Moods, film or TV, services, 90 minutes, gems. No language or decade |
| Only two people | 10 | Rooms of 2 to 6 |

## Gaps, in suggested order

1. Invite link that opens the room, or the download page for friends without Pickd. Today the invite is copied text with a code
2. Delete my account, in the app. Google Play also requires this of apps with accounts
3. Leave out films that are not released yet. No release date check exists in `DiscoveryService._passes`
4. (Already in the app: guests are not shown what they have watched)
5. "Not tonight": skip without teaching the taste engine
6. Language and decade filters

Not suggested: episode tracking. It is a common request for Queue, but that is a different kind of app.

Gaps 1 to 3 are planned for the next version, in `docs/taste-engine-tasks.md`.
