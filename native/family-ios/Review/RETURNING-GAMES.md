# Six more games for the iPhone arcade

## How a turn should feel

A child practices one target five times, then uses it again while playing. The first deliberate move starts the ranked attempt and live listening. The games use the same pace and voice controller as Flappy Glide. A verified repetition eases the challenge to 55% of its current speed, with a six-second window and a one-second recovery. Another accepted repetition refreshes that window. Motor successes and practice repetitions stay separate.

The pace now climbs by 20% at 15 seconds, then by 10% of the starting speed every 15 seconds, up to three times the opening speed. Echo can remind the child at the first increase and every other increase after that. His reminder waits while help is active. Each returning game keeps the target visible while help is active.

## Bubble Pop

The old batch of bubbles put the next speech turn after the action. Rising groups give the child a reason to slow the field before it fills. A swipe checks the entire path between touch samples. Gold twins pop as a pair, so a child can aim for either bubble or their bridge. One pair escaping costs at most one heart. A short grace interval protects against a cascade of misses.

On a phone, sweep through three bubbles, reverse over the same spot, then miss a pair. Look for one score per bubble and one heart lost at most. Compare the upward speed of a group already on screen before and after speaking.

## Feed Echo

The picture request keeps reading out of the task. The child can tap or drag fruit. The tray starts with three choices, then grows to four at four matches and five at ten. Speaking slows the rotation. An off-target drop returns the fruit safely. The first match teaches the rule. Waiting alone never costs a heart, so this can share the No rush filter with Dino Dig.

Try the two most similar fruits on a small screen. Hold one still while the tray rotates and verify it stays under the finger. Check a dropped fruit, an incorrect choice and an entire rotation without interaction.

## Soccer Goal

The previous automatic score after repeated misses made aiming unreliable. The new kick uses the actual swipe and the keeper's visible position when released. The first two goals at level one introduce aiming before the keeper moves. Speaking slows the keeper and lets a close kick bend around a save.

Try a corner, a direct block, a kick just past an outstretched hand and four wide misses. Repeat the close kick while help is active. A downward swipe should leave the ball ready. A clearly wide kick should never become a goal.

## Hoops

The visible arc lets the child line up a shot with a sliding basket. The first level-one basket stays still for one score. Speech slows the target and draws near misses toward the rim. Assist fades with the shared timer. The release fixes the shot so a change in speed during the flight does not invalidate the guide.

Check a clean basket, a rim graze and a shot released as the basket reverses. Compare the same near miss with and without help. On short phones, verify that the top of the arc stays visible and that the ball is clear of the microphone controls.

## Block Stacker

Ending after three floors interrupted a good run. The workshop now scrolls as the tower grows and keeps a bounded number of visible rows. Small offsets trim the next platform. Gold milestones restore its full width. A miss grants extra space on the next attempt.

At full help, the snap radius grows from 5.2% to 16.7% of the field width. The drop should still feel immediate. Compare centered, near-edge and clear misses. Tap twice during landing and confirm that only one block lands. Check a long run through a gold milestone with Reduce Motion enabled.

## Choo-Choo Train

Hold to drive and release at the flag. Early release is safe. An overshoot costs at most one heart per hold. After a stop the child can take as much time as needed to drag a friend into the coach. A missed drag widens the boarding target.

Speech slows the train and widens the stopping zone. At opening speed the zone takes about one second to cross, or about three seconds with full help. Check an early brake, a late stop, and a release as the boost expires. Entering an expanded zone should keep its benefit through release. Pause during a hold and verify that driving does not continue by itself.

## Verification

Run `python3 tests/check-games.py` from the native project. Run `python3 tests/render-games.py --only bubbles feed soccer hoops stack train` and repeat with `--powered`. Use `--charge 3` for all twelve warmups. The renderer supplies sample voice state. It does not exercise the physical microphone.

On the phone, check a quiet pause, a wrong word, a cue from the speaker, a target sound and a second sound during a boost. Verify that leaving or changing profiles cannot credit a late callback. Any of the twelve games can be the prize after Today's story: a whole run with no charge-up and no ranked try.
