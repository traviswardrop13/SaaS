"""Guard the child-facing Home, adult gate and navigation. Run the layout and
catalog-routing tests alongside this for the actual Swift views and actions."""
from pathlib import Path
import re

sources = Path(__file__).resolve().parents[1] / "SonaNativePreview" / "Sources"
def source(name):
    return (sources/(name+'.swift')).read_text()
home = source("HomeView").split("private struct NativeHomeArtwork")[0]
app = source("SonaNativePreviewApp")
games = source("GamesView")
adult = source("GrownUpsView")
tabs = app.split("private var mainTabs:",1)[1].split("private func experienceContent",1)[0]
assert not any(s in home for s in ["What should we play?", "HomeIdeaField", "homeExamples", "mic.fill",
    "rotateIdeas", "Task.sleep", "home-levels", "home-target-sound", "home-daily-goal", "home-books-tag"]), "Remove the creator, mic, levels and goal from the child's Home"
assert 'Image(buddy.asset)' in home and 'Button(action: onGrownUps)' in home
assert 'Come back tomorrow!' in home and '.disabled(complete)' in home and 'play.fill' in home
assert 'home-practice' in home and 'streak > 0' in home and 'Button(action: onRewards)' in home
assert 'onRewards: { sheet = .collection }' in tabs and 'NativeRewardsHost(' in app
assert 'practice?.goal' in adult and 'displayedSound' in adult
assert re.findall(r'\.tabItem \{ Label\("([^"]+)"', tabs) == ["Home","Games","Books"]
assert 'My world' in games and 'StudioPassportHome(' in app and 'Destination.world' not in app
assert 'Make a game or book' in home and 'shelf?.create?("game")' in home
assert 'create: { newStudioAction($0) }' in app and 'sheet = .studioCatalog' in app
request = app.split('else if let request = newStudioRequest,',1)[1].split('Back to the shelf',1)[0]
assert 'newStudioStart(request.kind' in request and 'StudioCatalogGate(entry: entry)' in request
gate = adult.split('struct StudioCatalogGate:',1)[1].split('struct GrownUpsCodeCheck:',1)[0]
assert 'GrownUpsCodeCheck' in gate and 'if unlocked {' in gate and 'entry.editor()' in gate
for view in [games, source('BookShelfView')]:
    assert 'StudioCreateButton' not in view
# No leaderboard and no ranked tries; a finished game shows one number (31 Dec 2026).
result = source("NativeGuidedArcadeView").split("private var result: some View",1)[1]
for view in [source('DailyArcadeView'), games, result]:
    assert not any(s in view for s in ['eaderboard', 'anked reps', 'tries left', 'Best today', 'Best ever', 'Practice round', 'Play for practice'])
assert result.count('.font(.system(size:') == 1 and 'run.total' in result
print("PASS child Home, three tabs, adult creation, goal, rewards, one number after a game, and My world on Games")
