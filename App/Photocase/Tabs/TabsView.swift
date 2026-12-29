#if os(iOS)
    import PhotocaseAppModel
    import PhotocaseCore
    import SwiftUI

    /// A narrow window: the tabs in the place of the sidebar (BROWSE-60.1).
    struct TabsView: View {
        let model: AppModel
        let picker: FolderPicker
        let behind: GridBehind
        let cursor: SearchCursor
        @Binding var renamedLine: TagPath?
        @Environment(\.horizontalSizeClass) private var sizeClass
        @State private var width = 0.0
        /// How far the page of `選集` is scrolled.
        @State private var page = ScrollPosition()

        var body: some View {
            TabView(selection: selection) {
                Tab(AppTab.library.title, systemImage: "photo.on.rectangle.angled", value: AppTab.library) {
                    stack(.library) { place(0, in: .library) }
                }
                Tab(AppTab.collections.title, systemImage: "rectangle.stack.fill", value: AppTab.collections) {
                    stack(.collections) { CollectionsPage(model: model, picker: picker, position: $page) }
                }
                Tab(value: AppTab.search, role: .search) {
                    stack(.search) { place(0, in: .search) }
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            // An open photo lies over all of it.
            .accessibilityHidden(model.viewer != nil)
            .onGeometryChange(for: Double.self) {
                $0.size.width + $0.safeAreaInsets.leading + $0.safeAreaInsets.trailing
            } action: {
                width = $0
            }
            .onChange(of: width) { fit() }
            .onChange(of: sizeClass) { fit() }
            .onChange(of: model.topRequest) {
                if model.tab == .collections {
                    withAnimation { page.scrollTo(edge: .top) }
                } else {
                    behind.grid?.scrollToTop()
                }
            }
        }

        private func fit() {
            if width > 0 { model.fit(width: width, isCompact: sizeClass == .compact) }
        }

        /// The system calls it with the same tab too, where that is pressed again.
        private var selection: Binding<AppTab> {
            Binding {
                model.tab ?? .library
            } set: {
                model.choose($0)
            }
        }

        private func stack(_ tab: AppTab, @ViewBuilder root: () -> some View) -> some View {
            NavigationStack(path: Step.path(in: tab, of: model)) {
                root()
                    .toolbarVisibility(model.isSelecting ? .hidden : .automatic, for: .tabBar)
                    .navigationDestination(for: Step.self) { step in
                        place(step.index, in: tab)
                            .toolbarVisibility(model.isSelecting ? .hidden : .automatic, for: .tabBar)
                    }
            }
        }

        private func place(_ index: Int, in tab: AppTab) -> some View {
            PlaceView(
                model: model, picker: picker, behind: behind, cursor: cursor, tab: tab, index: index,
                renamedLine: $renamedLine)
        }
    }
#endif
