#if os(macOS)
import SwiftUI

#if !STUDIO_ART_GEOMETRY_ONLY
struct StoryPreview: View {
    let activity: StudioActivity

    var body: some View {
        if activity.kind == "book", activity.isValid {
            Reader(book: activity).id(activity.id)
        } else {
            Text("Choose a story to open the book.").foregroundStyle(SonaPalette.muted)
        }
    }

    private struct Reader: View {
        let book: StudioActivity
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var page = ReviewStoryPage()
        @State private var forward = true

        @ViewBuilder private func previewScene(_ story:StudioActivity,_ i:Int) -> some View {
            #if STUDIO_SCRIPT_STAGE
            if let program = story.steps[i].script {
                StudioScriptPoster(source:program,book:true).id(program)
            } else {
                StudioIllustration(activity:story,index:i)
            }
            #else
            StudioIllustration(activity:story,index:i)
            #endif
        }
        private var branch: StudioActivity { book.reading(alternate: page.alternate) }
        private var last: Bool { page.index == book.steps.count-1 }
        private var choice: StudioFork? { page.index == 1 ? book.fork : nil }

        var body: some View {
            GeometryReader { viewport in
                let controls: CGFloat = choice == nil ? (last ? 346 : 294) : (viewport.size.width > 460 ? 340 : 415)
                let artWidth = min(640, max(222, (viewport.size.height - controls) * 5/3))
                let content = VStack(alignment: .leading, spacing: 14) {
                    progress
                    spread(artWidth: artWidth)
                        .id(page)
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .offset(x: forward ? 22 : -22).combined(with: .opacity),
                            removal: .opacity))
                    navigation
                }
                .frame(maxWidth: 640, alignment: .leading)
                ViewThatFits(in: .vertical) {
                    content.fixedSize(horizontal: false, vertical: true)
                    ScrollView { content }.id(page)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(SonaPressStyle())
            .foregroundStyle(SonaPalette.ink)
        }

        private var progress: some View {
            HStack(spacing: 10) {
                Text("Page \(page.index+1) of \(book.steps.count)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                HStack(spacing: 4) {
                    ForEach(book.steps.indices, id: \.self) { i in
                        Capsule().fill(i <= page.index ? SonaPalette.teal : SonaPalette.mint)
                            .frame(width: i == page.index ? 18 : 7, height: 7)
                    }
                }.accessibilityHidden(true)
                Spacer()
                if page.index > 0 {
                    Button { turn(.restart) } label: {
                        Label("Restart", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(SonaPalette.teal)
                    }
                }
            }
            .frame(minHeight: 25)
        }

        private func spread(artWidth: CGFloat) -> some View {
            let step = branch.steps[page.index]
            return VStack(alignment: .leading, spacing: 14) {
                if page.index > 1, let fork = book.fork {
                    Text(verbatim: page.alternate ? fork.right : fork.left)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(SonaPalette.teal)
                }
                previewScene(branch, page.index)
                    .aspectRatio(5/3, contentMode: .fit)
                    .frame(maxWidth: artWidth).frame(maxWidth: .infinity)
                HStack(alignment: .center, spacing: 15) {
                    Text(verbatim: step.text)
                        .font(.system(size: 21, weight: .semibold, design: .rounded))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 3) {
                        StudioIllustrationWord(word: step.word)
                            .frame(width: 48, height: 48).accessibilityHidden(true)
                        Text(verbatim: step.word)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(SonaPalette.teal)
                    .padding(10).frame(minWidth: 94)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                }
                if last {
                    Text("The end").font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(SonaPalette.teal).frame(maxWidth: .infinity)
                }
            }
        }

        private var navigation: some View {
            VStack(alignment: .leading, spacing: 10) {
                if let fork = choice {
                    Text("Which way should we go?")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            choiceButton(fork.left, right: false).frame(minWidth: 221)
                            choiceButton(fork.right, right: true).frame(minWidth: 221)
                        }
                        VStack(spacing: 8) {
                            choiceButton(fork.left, right: false)
                            choiceButton(fork.right, right: true)
                        }
                    }
                }
                HStack(spacing: 14) {
                    if page.index > 0 {
                        Button { turn(.back) } label: {
                            Label("Back", systemImage: "chevron.left").frame(minHeight: 44)
                        }
                        .keyboardShortcut(.leftArrow, modifiers: [])
                    }
                    Spacer()
                    if last {
                        if book.fork != nil {
                            Button("Try the other path") { turn(.otherEnding) }
                                .foregroundStyle(SonaPalette.teal)
                        }
                        Button { turn(.restart) } label: {
                            action("Read again", icon: "arrow.counterclockwise")
                        }
                    } else if choice == nil {
                        Button { turn(.next) } label: {
                            action("Next page", icon: "chevron.right")
                        }
                        .keyboardShortcut(.rightArrow, modifiers: [])
                    }
                }
                .font(.system(size: 15, weight: .bold, design: .rounded))
            }
        }

        private func action(_ label: String, icon: String) -> some View {
            HStack(spacing: 10) {
                Text(verbatim: label)
                Image(systemName: icon)
            }
            .foregroundStyle(.white).padding(.horizontal, 20).frame(minHeight: 46)
            .background(SonaPalette.teal, in: Capsule())
        }

        private func choiceButton(_ text: String, right: Bool) -> some View {
            Button { turn(.choose(right)) } label: {
                HStack(spacing: 10) {
                    previewScene(book.reading(alternate: right), 2)
                        .frame(width: 78, height: 58).accessibilityHidden(true)
                    Text(verbatim: text)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    Spacer(minLength: 1)
                    Image(systemName: "chevron.right").foregroundStyle(SonaPalette.teal)
                }
                .padding(8).padding(.trailing, 4)
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(SonaPalette.teal.opacity(0.3), lineWidth: 1))
            }
        }

        private func turn(_ action: ReviewStoryPage.Turn) {
            let next = page.turning(action, in: book)
            forward = next.index > page.index
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.21)) { page = next }
        }
    }
}
#endif
#endif
