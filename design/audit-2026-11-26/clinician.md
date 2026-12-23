# SLP dashboard review · November 26, 2026

**A single Add a family form now takes a clinician from choosing a plan to sharing a working login.** They can enter a parent’s email or copy the login message themselves. The daily goal and game interests sit behind one optional control. The dashboard keeps its existing navigation.

[View the form](family-plan.png) · [Read the local browser walkthrough](family-walkthrough.json)

| Area reviewed | What changed or was verified |
| --- | --- |
| Sign-in and family accounts | The clinician’s first verified sign-in creates their account once. A family gets its own username and password. Failed email delivery leaves the clinician with a working message to copy. |
| Caseload and passwords | Opening another client while a password reset is in flight keeps the response with the original client. An interrupted refresh offers a retry. A failed save leaves the prior plan available. |
| Each client’s plan | An SLP can choose up to three target sounds, a daily rep goal, and game interests. They can also change only the goal or only the games. Preferred games move up within the existing shelves during the plan. |
| Homework and progress | Trying a partially failed group assignment again sends only the outstanding assignments. Assignment dates and practice totals survive retries. The family’s local day determines which day receives the reps. |
| Family consent | Signing in gives access. Sharing starts when the parent chooses it. An interrupted connection can be retried. Ending an assignment returns the family to its own choices. |
| Other dashboard actions | Local suites exercised Session games and in-session play, Today, Caseload, Settings, plan access, clinician feedback, export, and phone-size layouts. |

## Local verification

In two separate browser profiles, a test clinician chose S, 30 reps a day, and Food. The family signed in with the credentials extracted from the captured email and agreed to share. Its Home showed S, the chosen goal, and a food game first in its group. The clinician reopened the joined client and saw the same plan. All 15 requests succeeded. Separate tests exercised a refused email, repeat sign-in, an interrupted invitation, and a failed roster save.

The dashboard passed 571 checks across its main screens, layout, Session games, and client workflows. The family-login suite passed 193 checks. The family browser passed 56 homework checks and 178 referral checks. The native app passed 78 practice-rule tests, 97 migration tests, 21 connection tests, and 50 login and reporting checks. The dashboard production build and native iPhone simulator build passed locally. Live inbox delivery, live billing, and a physical iPhone were outside this local run.
