//
//  MainView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import SwiftUI

struct MainView: View {
    @State private var navigator = Navigator.this
    @State private var downloads = Downloads.this
    #if os(iOS)
        @State private var center = InstallCenter.this
        @State private var installed = InstalledApps.this
    #endif

    var body: some View {
        #if os(macOS)
            NavigationSplitView {
                List(AppSection.allCases, selection: sidebarSelection) { section in
                    Label(section.title, systemImage: section.systemImage)
                        .badge(section == .downloads ? downloads.runningTaskCount : 0)
                        .tag(section)
                }
                .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            } detail: {
                page(for: navigator.section)
                    .frame(minWidth: 520, minHeight: 420)
            }
            // An IPA dropped anywhere on the window or opened from Finder.
            .onOpenURL { navigator.open($0) }
            .dropDestination(for: URL.self) { urls, _ in
                urls.first.map(navigator.open) ?? false
            }
        #else
            tabs
                // Up here because the rows that ask for them move to another
                // section as soon as an app is installed or gone.
                .sheet(item: $center.presented) { InstallSheet(manifest: $0) }
                .alert(
                    problemTitle,
                    isPresented: Binding { installed.problem != nil } set: { if !$0 { installed.problem = nil } },
                    presenting: installed.problem,
                ) { _ in
                    Button("OK") {}
                } message: { problem in
                    Text(problem.isInstalling ? "Try again in a moment." : "You can install it again from here.")
                }
        #endif
    }

    #if os(iOS)
        private var problemTitle: Text {
            guard let problem = installed.problem else { return Text(verbatim: "") }
            return problem.isInstalling
                ? Text("iOS is still installing \(problem.appName)")
                : Text("\(problem.appName) is no longer on this device")
        }

        @ViewBuilder
        private var tabs: some View {
            if #available(iOS 18.0, *) {
                TabView(selection: $navigator.section) {
                    ForEach(AppSection.allCases.filter { $0 != .search }) { section in
                        Tab(section.title, systemImage: section.systemImage, value: section) {
                            page(for: section)
                        }
                        .badge(section == .downloads ? downloads.runningTaskCount : 0)
                    }
                    Tab(value: AppSection.search, role: .search) {
                        page(for: .search)
                    }
                }
                .activateSearchWhenSearchTabSelected()
                .sidebarAdaptableTabView()
            } else {
                TabView(selection: $navigator.section) {
                    ForEach(AppSection.allCases) { section in
                        page(for: section)
                            .tabItem { Label(section.title, systemImage: section.systemImage) }
                            .badge(section == .downloads ? downloads.runningTaskCount : 0)
                            .tag(section)
                    }
                }
            }
        }
    #endif

    @ViewBuilder
    private func page(for section: AppSection) -> some View {
        switch section {
        case .home: HomeView()
        case .search: SearchView()
        #if os(macOS)
            case .installed: InstalledListView()
            case .sideload: SideloadView()
            case .accounts: AccountView()
        #endif
        case .downloads: DownloadView()
        case .settings: SettingView()
        }
    }

    #if os(macOS)
        private var sidebarSelection: Binding<AppSection?> {
            Binding {
                navigator.section
            } set: { section in
                if let section {
                    navigator.section = section
                }
            }
        }
    #endif
}

#if os(macOS)
    /// Menu commands that jump to a section by keyboard shortcut.
    struct SectionCommands: Commands {
        var body: some Commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { Navigator.this.section = .settings }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .sidebar) {
                Button("Search") {
                    Navigator.this.section = .search
                    SearchFieldFocus.shared.requestFocus()
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            CommandGroup(replacing: .help) {}
        }
    }
#endif
