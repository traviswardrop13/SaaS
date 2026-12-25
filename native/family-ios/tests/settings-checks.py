"""Render Settings with synthetic profiles and check gated actions. macOS SwiftUI, no network."""
import subprocess, sys, tempfile
from pathlib import Path
root = Path(__file__).resolve().parents[1]
src = root / "SonaNativePreview/Sources"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp(prefix="sona-settings-"))
out.mkdir(exist_ok=True, parents=True)
def read(name): return (src / (name + '.swift')).read_text()
grown = read('GrownUpsView')
prefs = read('NativeFamilyPreferencesView')
players = read('PreviewFamilyRoster')
for key in ('players studio progress sounds player-settings storefront parent-premium-restore weekly-report '
            'change-password family-login studio-login studio-retry stop-sharing feedback backup game-previews '
            'sound-position sound-clear challenge answer error unlock close').split():
    assert f'"grownups-{key}"' in grown, f"missing accessibility hook for {key}"
for token in ['if unlocked {', 'GrownUpsCodeCheck { unlocked = true }', 'guard answer == digits.map(String.init).joined()',
              'Button("Stop sharing", role: .destructive)', 'if !assignedSounds.isEmpty, let homework', 'onToggleFocus(sound)',
              'if sharingProgress', 'if let familyUsername', 'if let sessionQuickStart', 'Label("Privacy"', 'Label("Terms"']:
    assert token in grown, token
assert 'player.id != activeID' in players and 'players.count > 1' in players and 'role: .destructive' in players
for token in ['loadedOwner == owner, records.activeID == owner', 'if let assignment = preferences.assignmentPosition',
              'Button("Reset progress", role: .destructive)', 'working || !validAge || !hasChanges',
              'if !preferences.sound', 'if !validAge', '.accessibilityIdentifier("family-settings-save")']:
    assert token in prefs, token
print('PASS settings destinations, therapist locks, player ownership and confirmation guards')

# Render actual SwiftUI with synthetic fixture data. SwiftUI on macOS has no
# iOS keyboard/navigation bars, so the harness hosts just screen contents.
palette = read('HomeView').split('struct HomeView:')[0].replace('import UIKit','import AppKit')
buddy = read('FirstRunView').split('/// A local, two-screen welcome')[0]
helpers = r'''
struct FamilyHomework { var sounds:[String]; let title="Speech practice"; let note="Repeat the sounds in words." }
struct NativeSetupDraft {
    static let interestIDs = ["sports","music","dinosaurs","food"]
    static func interestLabel(_ id:String) -> String { id == "sports" ? "Running" : id == "food" ? "Fruit" : id.capitalized }
    static func isValidAge(_ age:String) -> Bool { age.isEmpty || (2...14).contains(Int(age) ?? 0) }
}
enum NativeFamilyRules { enum Operation { case savePreferences, resetProgress, turnSoundOn } }
typealias NativeFamilyChildID = String
class NativeFamilyState: ObservableObject { var activeID: String? = "1" }
// ImageRenderer cannot draw AppKit text fields or menus. NavigationLink
// also appears disabled without a live navigation stack. Use inert controls
// with the actual SwiftUI labels, and static text for the field contents.
struct PreviewAction<Destination:View,Content:View>:View {
    @ViewBuilder var destination: () -> Destination
    @ViewBuilder var label: () -> Content
    var body:some View { Button(action:{}) { label() }.buttonStyle(FamilySettingsPress()) }
}
struct StaticField: View {
    let placeholder: String
    let text: Binding<String>
    init(_ placeholder: String,text: Binding<String>) { self.placeholder = placeholder; self.text = text }
    var body: some View {
        Text(text.wrappedValue.isEmpty ? placeholder : text.wrappedValue)
            .foregroundStyle(text.wrappedValue.isEmpty ? GrownUpsPalette.muted : GrownUpsPalette.ink)
            .frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct NativePracticeSummary {
    struct Goal { let n,goal:Int }
    var parentProgress:ParentProgressSummary
    var goal = Goal(n:12,goal:20)
}
struct BookBookmark: Codable {}
struct TherapistQuickStartView: View { var body: some View {EmptyView()} }
struct NativeFamilyFeedbackView: View { var body: some View {EmptyView()} }
struct FamilyChangePasswordView: View {
    let onChangePassword:(String,String) async throws -> Void
    var body: some View { EmptyView() }
}
enum NativeSetupDemoKind { case fruit, piano }
struct NativeSetupDemoView:View { let kind:NativeSetupDemoKind; var body:some View {EmptyView()} }
struct StudioEntry {
    let subtitle="Create games and books about things your child loves. Included with Premium."
    let needsLogin=false
    let retry:(() -> Void)? = nil
    func editor() -> AnyView { AnyView(EmptyView()) }
}
extension EnvironmentValues { var studioEntry:StudioEntry? { StudioEntry() } }
private func imageForProfile(_ name:String)->Image {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name + ".imageset")
    let path = try! FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys:nil).first { ["png","jpg","jpeg"].contains($0.pathExtension) }!
    return Image(nsImage:NSImage(contentsOf:path)!)
}
'''
# Remove only the navigation shell, compile every inner route and label.
grown = grown[:grown.index('    var body: some View {')] + '''
    var body: some View { settings.familySettingsContent() }
''' + grown[grown.index('    private var playerCard:'):grown.index('/// The local parent check')]
grown = grown.replace('private var soundPage:', 'var soundPage:')
prefs = prefs[prefs.index('private struct NativeFamilyPreferences:'):prefs.index('    private func refreshWordCheckHelp()')]
prefs = prefs[:prefs.index('        .toolbar {')] + '''    }
    private func perform(_ action:NativeFamilyRules.Operation) {}
    private func load() async {}
    init(assigned:Bool) {
        records = NativeFamilyState()
        _preferences = State(initialValue: NativeFamilyPreferences(name:"Avery",age:"6",position:"i",start:"",
            assignmentPosition:assigned ? "m" : nil,sound:true,interests:["space","animals"],
            positions:[.init(value:"i",enabled:true)]))
        _loadedOwner = State(initialValue:"1")
        _name = State(initialValue:"Avery")
        _age = State(initialValue:"6")
        _interests = State(initialValue:["space","animals"])
    }
''' + prefs[prefs.index('    private var profile:'):] + '}\n'
gate = read('GrownUpsView').split('struct GrownUpsCodeCheck: View {')[1]
gate = 'struct GrownUpsCodeCheck: View {'+gate.replace('(0..<4).map { _ in Int.random(in: 0...9) }','[2,7,5,1]')
swift = (root/'modules/SonaFamilyStorefront/Sources/SonaFamilyStorefront/EchoAction.swift').read_text() + palette + buddy + helpers + read('FamilySettingsStyle') + players + read('ParentPreviewProgressView') + grown + gate + prefs
for replacement in ['.navigationBarTitleDisplayMode(.inline)', '.keyboardType(.numberPad)', '.textInputAutocapitalization(.never)', '.textContentType(.givenName)']:
    swift = swift.replace(replacement,'')
swift = swift.replace('Image(player.buddy.asset)','imageForProfile(player.buddy.asset)').replace('ScrollView {','Group {')
swift = swift.replace('NavigationLink {','PreviewAction {').replace('Menu {','PreviewAction {').replace('TextField("','StaticField("')
swift += r'''
@main struct SettingsPreview {
    @MainActor static func main() throws {
        let user = PreviewPlayer(id:"1",number:1,targetSound:"R",displayName:"Avery")
        let other = PreviewPlayer(id:"2",number:2,buddy:.fox,targetSound:"S",displayName:"Taylor")
        let summary = ParentProgressSummary(thisWeek:83,lastWeek:53,gameWeek:55,days:[true,true,true,true,false,false,false],daysPracticed:4,todayIndex:3,sounds:[])
        let assigned = ParentProgressSummary(thisWeek:5,lastWeek:12,gameWeek:5,homeworkToday:.init(n:5,goal:10),
            days:[true,false,false,false,false,false,false],daysPracticed:1,todayIndex:0,
            sounds:[.init(id:"R",title:"R",count:5,steps:[])])
        let story = ParentProgressSummary(thisWeek:0,lastWeek:0,gameWeek:12,
            days:[true,false,false,false,false,false,false],daysPracticed:1,todayIndex:0,sounds:[])
        precondition(assigned.totalWeek == 10 && assigned.homeworkToday?.n == 5 && story.totalWeek == 12)
        let screen = GrownUpsView(targetSound:.constant("R"),player:user,players:[user,other],onSwitchPlayer:{_ in},onAddPlayer:{},familyUsername:nil,sharingProgress:false,homework:nil,displayedSound:"R",practice:NativePracticeSummary(parentProgress:summary),focusOptions:["R","S","L","THV"],playerSettings:{AnyView(EmptyView())},onFamilyLogin:{},onChangePassword:{_,_ in},onStopSharing:{},storefront:{AnyView(EmptyView())},parentPremiumRestore:{AnyView(EmptyView())},movingPhones:{AnyView(EmptyView())},weeklyReport:{AnyView(EmptyView())})
        let profiles = PreviewPlayersView(players:[user,other],activeID:user.id,onSelect:{_ in},onAdd:{},onRemove:{_ in true})
        let pages = [("settings",AnyView(screen)), ("sounds",AnyView(screen.soundPage)), ("players",AnyView(profiles)),
                     ("gate",AnyView(GrownUpsCodeCheck{})), ("preferences",AnyView(NativeFamilyPreferencesView(assigned:false))),
                     ("assigned",AnyView(NativeFamilyPreferencesView(assigned:true))),
                     ("homework",AnyView(ParentProgressView(selectedSound:"R",snapshot:assigned,onSendProgress:{true}))),
                     ("story",AnyView(ParentProgressView(selectedSound:"R",snapshot:story))),
                     ("progress",AnyView(ParentProgressView(selectedSound:"R",snapshot:summary,onSendProgress:{true})))]
        for (width, size, suffix) in [(CGFloat(320), DynamicTypeSize.large, "320"),(390,.large,"390"),(320,.accessibility2,"320-ax")] {
            for (name,view) in pages {
                let frame = view.fixedSize(horizontal:false,vertical:true)
                    .frame(width:width).foregroundStyle(GrownUpsPalette.ink)
                    .background(GrownUpsPalette.paper).environment(\.colorScheme,.light).tint(GrownUpsPalette.teal)
                    .environment(\.dynamicTypeSize,size)
                let renderer = ImageRenderer(content:frame)
                renderer.scale = 2
                let cg = renderer.cgImage!
                precondition(cg.width == Int(2*width) && cg.height > 200)
                let png = NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:])!
                let file = URL(fileURLWithPath:CommandLine.arguments[2]).appendingPathComponent("\(name)-\(suffix).png")
                try png.write(to:file); print(file.path,cg.width,cg.height)
            }
        }
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp)/'Preview.swift'
    source.write_text(swift)
    subprocess.run(['swiftc','-DSONA_STUDIO','-parse-as-library','-suppress-warnings','-Xfrontend','-disable-sandbox','-module-cache-path',out/'modules',source,'-o',tmp+'/preview'],check=True)
    subprocess.run([tmp+'/preview',root/'SonaNativePreview/Assets.xcassets',out],check=True)
