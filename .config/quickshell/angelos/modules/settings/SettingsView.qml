pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import QtQml.Models
import qs.config
import qs.services
import qs.widgets
import qs.modules.settings.views
import qs.modules.settings.dresses
import qs.modules.settings.p5

// Settings content (frame, navigation, pages). Hosted by SettingsWindow.
// Every page and every section is described once, here (pageList, runs) and in the pages'
// own QML; the views (Config.settingsUi.view, modules/settings/views) are only ways of
// laying them out:
//   sidebar      like macOS's System Settings: search and the sections on the left, the
//                page on the right (what every install had before the views)
//   controlpanel a Win98 Control Panel: a folder of icons, a page fills the window
//   properties   a Win98 properties sheet: pick a section, its pages are tabs
//   tiles        big tiles under a big search field
// A view gives three slots — searchSlot (the search field), resultsSlot (what it finds),
// pageSlot (the page) — and this file puts its single search field, results list and page
// Loader into them, so a page is never built twice and plugins' pages work in every view.
// The keyboard is the same everywhere: Ctrl+F searches, ↓ from an empty search walks the
// view's navigation (arrows, Enter; typing searches again), Ctrl+PgUp/PgDn the sections,
// Ctrl+Tab the pages of a section, Alt+↑ goes up, Alt+←/→ through the history.
// The desktop skins (Config.settingsUi.skin: Windose, Stream) leave it in its own look. While the
// demon rules it is her grimoire (GrimoireBook): the sidebar becomes the book's spread, any
// other view is written on one parchment page inside the same leather cover — or the
// circle's own dress (story/circles.json → dress, modules/settings/dresses: the case file,
// the letter, the bill of fare…), the view written on its page the same way.
Item {
    id: win

    // the pages scroll under the pointer: their sliders and spin boxes take the wheel only once
    // the pointer rests on them (widgets/WheelGate, #93)
    readonly property int wheelRest: 400

    Component.onCompleted: {
        // built already open (LazyWindows, a new window): a legacy id turns into its page before
        // it becomes the first place of the history
        if (settingsNav.settingsOpen)
            redirect();
        lastLoc = loc;
        if (main)
            Shell.settingsView = win;
        Theme.settingsViews = Theme.settingsViews.concat([win]);
        if (typeof SettingsSearch.reload === "function")
            SettingsSearch.reload();
        else
            SettingsSearch.load();
        SettingsKeys.load();
        // built already open (LazyWindows, a new window): what opening does
        if (settingsNav.settingsOpen)
            opened();
    }
    Component.onDestruction: {
        if (Shell.settingsView === win)
            Shell.settingsView = null;
        if (Shell.settingsActive === win)
            Shell.settingsActive = null;
        Theme.settingsViews = Theme.settingsViews.filter(v => v !== win);
    }
    function diagnostics() {
        return {
            page: win.settingsNav.settingsPage,
            sub: win.settingsNav.settingsSub,
            section: sectionOf(win.settingsNav.settingsPage),
            view: viewId,
            dress: dressId,
            viewStatus: viewLoader.status,
            atHome: atHome,
            source: String(shownPage.source),
            status: atHome ? Loader.Ready : shownPage.status,
            sidebarVisible: !!viewItem && viewItem.sidebarVisible === true,
            settingsSkin: shownPage.item && shownPage.item.settingsSkin !== undefined ? shownPage.item.settingsSkin : atHome ? skin : "",
            plugin: shownPage.item && shownPage.item.loadedPlugin !== undefined ? shownPage.item.loadedPlugin : "",
            query: query,
            results: results.length,
            navActive: navActive
        };
    }
    property var hostWindow: null
    // hosted by SettingsOverlay: the whole monitor over the desktop, no window around it
    property bool overDesk: false
    // SettingsOverlay closing: the P5 window plays its way out, then `goneOut`
    property bool leaving: false
    signal goneOut
    // SettingsOverlay: the shot of the screen the P5 window freezes behind it ("": none)
    property string frozen: ""
    // where this window is: Shell for the main window, a SettingsNav for any other
    // (Shell.newSettingsWindow); the pages find it by Shell.settingsNavFor
    property var settingsNav: Shell
    readonly property bool main: settingsNav === Shell
    // the menu bar's System Settings menus act on the window in front
    readonly property bool windowActive: Window.active
    onWindowActiveChanged: if (windowActive)
        Shell.settingsActive = win
    // the page (or the one given) in a window of its own, next to this one
    function openNew(page, sub) {
        return Shell.newSettingsWindow(page || win.settingsNav.settingsPage, page ? sub : win.settingsNav.settingsSub);
    }
    // a click on a section, a page or a tile: a middle click (or Ctrl+click) opens it in a new
    // window, like a link in a browser — then true, and the view does nothing more
    function clickedNew(mouse, page) {
        if (mouse.button !== Qt.MiddleButton && !(mouse.modifiers & Qt.ControlModifier))
            return false;
        openNew(page);
        return true;
    }
    readonly property Item frame: desktop10 ? viewLoader : mac ? macFrame : pxFrame
    readonly property var pageItem: atHome ? null : shownPage.item
    // the page in front is up: its loaded page, or P5's own rows for it (P5 draws the catalog itself)
    readonly property bool pageUp: atHome ? false : p5 ? !!p5Loader.item && p5Loader.item.pageId === win.settingsNav.settingsPage && p5Loader.item.pageReady : !!shownPage.item
    // while the demon rules (Y2K → Angel or demon → Settings in hell): a grimoire (GrimoireBook)
    // or a circle's own dress (HellLook.settingsPick)
    readonly property string dressId: Angel.demon ? HellLook.settingsPick : ""
    readonly property bool grimoire: dressId === "grimoire"
    readonly property bool dressed: dressId !== "" && !grimoire
    readonly property bool hellDress: grimoire || dressed
    // …written by hand: every PxText in this window takes the grimoire's script (Theme.fontScript)
    // (the letter, lust's dress, is handwritten too)
    readonly property var scriptHost: grimoire || dressId === "letter" ? win.Window.window : null
    readonly property var inkHost: hellDress ? win.Window.window : null
    // Classic stays the default; Windose and Stream are optional settings skins. Golden Gate is
    // the whole desktop's skin (services/GoldenGate): here it is macOS's System Settings — its
    // own view (views/MacView.qml), the Windows 11 look's cards drawn as a Mac's grouped rows
    readonly property string skin: ["classic", "windose", "stream", "goldengate", "serp"].includes(Config.settingsUi.skin) ? Config.settingsUi.skin : "classic"  // serp-skin
    readonly property bool mac: (skin === "goldengate" || skin === "serp") && !hellDress  // serp-skin
    readonly property string settingsSkin: hellDress ? "classic" : mac ? "goldengate" : fluent ? "classic" : skin
    readonly property var macHost: mac ? win.Window.window : null
    // the P5 window (modules/settings/p5) when it is the look picked (services/SettingsLook): its own
    // frame, sections, card and search, the settings straight from the catalog; hell's dresses
    // and Golden Gate keep theirs
    readonly property bool desktop10: Theme.desktop10 && !hellDress
    readonly property bool p5: !hellDress && !mac && !desktop10 && SettingsLook.p5
    // (there is no simple view or Expert any more: every page is a click away)
    readonly property bool expert: true

    // ---- the views ----
    readonly property var views: [
        {
            "id": "win11",
            "file": "Win11View.qml",
            "label": I18n.t("Как в Windows 11", "Like Windows 11"),
            "hint": I18n.t("категории слева, карточки справа", "categories on the left, cards on the right")
        }
    ]
    // two looks only (2026-10-07): Windows 11 for the pixel skins, System Settings for Golden Gate
    readonly property string viewId: desktop10 ? "desktop10" : mac ? (skin === "serp" ? "serp" : "mac") : "win11"  // serp-skin
    // the Windows 11 look: a category with several pages has a page of its own ("cat:<id>",
    // CategoryPage), sub-pages unfold in place (PxGroup), every setting is a card (SettingRow)
    readonly property bool fluent: viewId === "desktop10" || viewId === "win11" || viewId === "mac" || viewId === "serp"  // serp-skin
    readonly property bool pixelLayout: skin === "classic" && !p5 && !hellDress && viewId === "win11"
    readonly property var viewItem: viewLoader.item
    // a folder of icons / the tiles: "home" is the view's own screen, no page on it
    readonly property bool hasHome: desktop10 || viewId === "controlpanel" || viewId === "tiles"
    readonly property bool atHome: hasHome && (win.settingsNav.settingsPage === "home" || win.settingsNav.settingsPage === "more" || (desktop10 && win.settingsNav.settingsPage === "main"))
    // properties: a section's pages and a page's sub-pages are its tabs, not links on the page
    readonly property bool ownsSubpages: viewId === "properties"
    // the grimoire's spread is the sidebar laid out as a book
    readonly property bool spread: grimoire && viewId === "sidebar"

    // ---- every page, by id: titles, the page loader, the search's crumbs ----
    // The tree (services/SettingsTree, modules/settings/tree.json): your account, the
    // categories and their pages, each put together from groups of the page files
    // (ComposedPage); plugins' own pages are in it too.
    readonly property var pageList: Object.keys(SettingsTree.pages).map(id => SettingsTree.pages[id])
    function pageEntry(id) {
        if (String(id).startsWith("cat:")) {
            const c = SettingsTree.categories.find(x => x.id === id.slice(4));
            return c ? {
                "id": id,
                "label": c.label,
                "icon": c.icon
            } : null;
        }
        return pageList.find(p => p.id === id) || null;
    }
    function labelOf(id) {
        const p = pageEntry(id);
        return p ? p.label : id;
    }
    // owner-only pages vanish in the public version, Plugin Studio is for developers
    function pageShown(id) {
        return SettingsTree.shown(pageEntry(id));
    }

    // ---- the sections: the tree's categories (the sidebar's lines, the folder's icons) ----
    readonly property var runs: [
        {
            "title": "",
            "sections": SettingsTree.categories
        }
    ]
    // what is shown: pages the user may see, sections with something left
    readonly property var visibleRuns: runs.map(r => ({
                "title": r.title,
                "sections": r.sections.map(s => Object.assign({}, s, {
                        "pages": s.pages.filter(id => win.pageShown(id))
                    })).filter(s => s.pages.length > 0)
            })).filter(r => r.sections.length > 0)
    readonly property var visibleSections: visibleRuns.reduce((a, r) => a.concat(r.sections), [])
    // your account as a section of its own (the sidebar's card; the folder's and the
    // properties' first entry)
    readonly property var accountSection: ({
            "id": "account",
            "label": labelOf(SettingsTree.accountPage),
            "icon": "heart",
            "tint": Theme.accent,
            "pages": [SettingsTree.accountPage]
        })
    // the views with a home show every section in its run, your account first
    readonly property var homeRuns: [
        {
            "title": I18n.t("Ты", "You"),
            "sections": [accountSection]
        }
    ].concat(visibleRuns)
    readonly property var navSections: [accountSection].concat(visibleSections)
    // the same as groups of sections (the grimoire's contents, Windose and Stream's home)
    readonly property var visibleGroups: visibleRuns.map(r => ({
                "title": r.title,
                "pages": r.sections.map(s => ({
                        "id": s.pages[0],
                        "label": s.label,
                        "icon": s.icon
                    }))
            }))
    readonly property var allPages: [pageEntry("account")].concat(visibleSections.reduce((a, s) => a.concat(s.pages.map(id => win.pageEntry(id))), [])).filter(p => !!p)
    // "home": the view's own screen (the folder, the tiles); the others open on Home (MainPage)
    readonly property string currentId: win.settingsNav.settingsPage === "home" || win.settingsNav.settingsPage === "more" ? (hasHome ? "account" : "main") : win.settingsNav.settingsPage
    readonly property var currentPage: currentId.startsWith("cat:") ? pageEntry(currentId) : allPages.find(p => p.id === currentId) || null
    function sectionFor(id) {
        return visibleSections.find(s => s.pages.includes(id)) || null;
    }
    function sectionOf(id) {
        if (id === "home" || id === "more")
            return hasHome ? "account" : "main";
        if (id === "account")
            return "account";
        if (String(id).startsWith("cat:"))
            return id.slice(4);
        const s = sectionFor(id);
        return s ? s.id : "";
    }
    // the section a page belongs to, your account included
    function navSectionOf(id) {
        const sid = sectionOf(id);
        return navSections.find(s => s.id === sid) || null;
    }
    function tintOf(id) {
        const s = sectionFor(id);
        return s ? s.tint : Theme.accent;
    }
    // the section's first page for its other pages ("‹ Sound" on System sounds)
    function parentOf(id) {
        const s = sectionFor(id);
        // the Windows 11 look: up from a page is its category's own page
        if (fluent)
            return s && s.pages.length > 1 ? "cat:" + s.id : "";
        return s && s.pages[0] !== id ? s.pages[0] : "";
    }
    // a section's first page lists the others as links
    function subpagesOf(id) {
        if (fluent)
            return [];
        const s = sectionFor(id);
        return s && s.pages[0] === id ? s.pages.slice(1).map(p => win.pageEntry(p)).filter(p => !!p) : [];
    }
    function sectionTarget(s) {
        return fluent && s.pages.length > 1 ? "cat:" + s.id : s.pages[0];
    }
    function openSection(s) {
        win.settingsNav.settingsPage = sectionTarget(s);
        win.settingsNav.settingsSub = "";
    }
    // the page's advanced groups: its sub-pages ("Title ›")
    readonly property var subTitles: pageItem && pageItem.advancedGroups ? pageItem.advancedGroups.map(g => g.title) : []
    // every place in the current section, in order: its pages, each with its sub-pages
    // (known for the open page only) — the properties' tabs, Ctrl+Tab everywhere
    readonly property var sectionLocs: {
        const s = navSectionOf(currentId);
        const out = [];
        for (const id of s ? s.pages : [currentId]) {
            out.push({
                "page": id,
                "sub": "",
                "label": labelOf(id),
                "child": false
            });
            if (id === currentId)
                for (const t of subTitles)
                    out.push({
                        "page": id,
                        "sub": t,
                        "label": t,
                        "child": true
                    });
        }
        return out;
    }
    function goLocOf(l) {
        if (win.settingsNav.settingsPage !== l.page)
            win.settingsNav.settingsPage = l.page;
        win.settingsNav.settingsSub = l.sub || "";
    }

    // ---- old page ids (the wizard, the tour, the helper, scripts) → their places in the tree ----
    Connections {
        target: win.settingsNav
        function onSettingsPageChanged() {
            win.redirect();
        }
    }
    // the skin changed the tree (SettingsTree.mac): a page the other one has leads to its place
    Connections {
        target: SettingsTree
        function onMacChanged() {
            win.redirect();
        }
    }
    function redirect() {
        const r = SettingsTree.resolve(win.settingsNav.settingsPage);
        if (r.page === win.settingsNav.settingsPage)
            return;
        win.settingsNav.settingsPage = r.page;
        if (r.to)
            showGroup(r.to);
    }
    // scroll to a group ("src/name") once the page is there, opening it if it is a sub-page
    function showGroup(ref) {
        pendingTarget = {
            "kind": "name",
            "target": String(ref).split("/").slice(-1)[0],
            "crumb": ""
        };
        targetTimer.restart();
    }

    // ---- moving around: the same keys in every view ----
    function navSection(delta) {
        const list = navSections;
        if (!list.length)
            return;
        let i = list.findIndex(s => s.id === sectionOf(win.settingsNav.settingsPage));
        if (atHome)
            i = delta > 0 ? -1 : 0;
        const next = list[((i < 0 ? 0 : i) + delta + list.length * 2) % list.length];
        openSection(next);
    }
    function navPage(delta) {
        const locs = sectionLocs;
        if (locs.length < 2 || atHome)
            return;
        const i = Math.max(0, locs.findIndex(l => l.page === currentId && l.sub === win.settingsNav.settingsSub));
        goLocOf(locs[(i + delta + locs.length) % locs.length]);
    }
    // up one level: a sub-page → its page → the section's first page → the view's home
    function goUp() {
        if (win.settingsNav.settingsSub !== "") {
            win.settingsNav.settingsSub = "";
            return true;
        }
        const parentId = parentOf(currentId);
        if (parentId) {
            win.settingsNav.settingsPage = parentId;
            return true;
        }
        if (hasHome && !atHome) {
            goHome();
            return true;
        }
        return false;
    }
    function goHome() {
        win.settingsNav.settingsPage = hasHome && !desktop10 ? "home" : "main";
        win.settingsNav.settingsSub = "";
    }
    // a page's subtitle, its first sentence (from the search index): the tiles' small print
    function pageHint(id) {
        const e = (SettingsSearch.entries || []).find(x => x.kind === "page" && x.page === id);
        const t = e && e.hint ? String(I18n.english ? e.hint.en : e.hint.ru) : "";
        const cut = t.search(/[.!?](\s|$)/);
        return cut > 0 ? t.slice(0, cut) : t;
    }
    // the pages opened most (the account's "Everyday", the tiles' row)
    function frequent(n) {
        // visits counted under old page ids count for their pages in the tree
        const raw = Config.settingsUi.usage || {};
        const usage = {};
        for (const id in raw) {
            const to = SettingsTree.resolve(id).page;
            usage[to] = (usage[to] || 0) + raw[id];
        }
        return Object.keys(usage).filter(id => usage[id] >= 2 && allPages.some(p => p.id === id)).sort((a, b) => usage[b] - usage[a]).slice(0, n).map(id => pageEntry(id));
    }

    // ---- "Revert changes" (properties): everything changed since the window opened ----
    property var sessionStep: null
    property bool sessionMarked: false
    readonly property bool sessionChanged: sessionMarked && Config.canUndo && Config.lastStep !== sessionStep
    function revertSession() {
        Config.flush();
        let guard = 60;
        while (Config.canUndo && Config.lastStep !== sessionStep && guard-- > 0)
            Config.undo();
    }

    // ---- history: ◀ ▶ like a browser (a page and its sub-page) ----
    property var backStack: []
    property var forwardStack: []
    property string lastLoc: ""             // set once at start, then by recordLoc (no binding)
    property bool travelling: false
    readonly property string loc: win.settingsNav.settingsPage + "|" + win.settingsNav.settingsSub
    onLocChanged: Qt.callLater(recordLoc)
    function recordLoc() {
        if (loc === lastLoc)
            return;
        if (!travelling) {
            backStack = backStack.filter(l => l !== loc).concat([lastLoc]).slice(-30);
            forwardStack = [];
            // how often each page is opened: the account page's "Everyday" follows it (a
            // category's own page is a way through, not a page anyone wants back)
            if (Config.ready && win.settingsNav.settingsOpen && win.settingsNav.settingsSub === "" && win.settingsNav.settingsPage !== "home" && win.settingsNav.settingsPage !== "more" && !win.settingsNav.settingsPage.startsWith("cat:")) {
                const u = Object.assign({}, Config.settingsUi.usage || {});
                u[win.settingsNav.settingsPage] = (u[win.settingsNav.settingsPage] || 0) + 1;
                Config.settingsUi.usage = u;
            }
        }
        travelling = false;
        lastLoc = loc;
    }
    Connections {
        target: win.settingsNav
        function onSettingsOpenChanged() {
            idleHome.running = !win.settingsNav.settingsOpen && win.main && Shell.settingsWarm;
            if (!win.settingsNav.settingsOpen) {
                win.backStack = [];
                win.forwardStack = [];
                win.sessionMarked = false;
                win.query = "";
                searchInput.text = "";
            } else
                win.opened();
        }
    }
    // the window kept hidden lets a heavy page go after a minute and holds Home instead (what
    // opening without a page shows anyway), then the engine gives back what the page held
    Timer {
        id: idleHome
        interval: 60000
        onTriggered: {
            if (win.settingsNav.settingsOpen || win.settingsNav.settingsPage === "main")
                return;
            win.settingsNav.settingsPage = "main";
            win.settingsNav.settingsSub = "";
            Qt.callLater(gc);
        }
    }
    function opened() {
        Config.flush();
        sessionStep = Config.lastStep;
        sessionMarked = true;
        Qt.callLater(focusSearch);
    }
    function goLoc(l) {
        const [p, sub] = l.split("|");
        travelling = true;
        win.settingsNav.settingsPage = p;
        win.settingsNav.settingsSub = sub || "";
        Qt.callLater(recordLoc);
    }
    readonly property bool canBack: backStack.length > 0
    readonly property bool canForward: forwardStack.length > 0
    readonly property string backTarget: canBack ? backStack[backStack.length - 1].split("|")[0] : "account"
    readonly property string backLabel: labelOf(backTarget)
    function back() {
        recordLoc();
        if (!canBack)
            return;
        const b = backStack.slice();
        const target = b.pop();
        backStack = b;
        forwardStack = forwardStack.concat([loc]);
        goLoc(target);
    }
    function forward() {
        recordLoc();
        if (!canForward)
            return;
        const f = forwardStack.slice();
        const target = f.pop();
        forwardStack = f;
        backStack = backStack.concat([loc]);
        goLoc(target);
    }
    // the home of the folder and tiles views, as the first crumb
    readonly property string homeLabel: viewId === "controlpanel" ? I18n.t("Панель управления", "Control Panel") : I18n.t("Все настройки", "All settings")
    // where you are, for the toolbar: Section › Page › Sub-page
    readonly property var crumbs: {
        const out = [];
        if (fluent) {
            const c = String(currentId).startsWith("cat:") ? SettingsTree.categories.find(x => x.id === currentId.slice(4)) : sectionFor(currentId);
            if (currentId === "account" || !c)
                out.push(labelOf(currentId));
            else {
                if (c.pages.length > 1 || currentId.startsWith("cat:"))
                    out.push(c.label);
                if (!currentId.startsWith("cat:"))
                    out.push(labelOf(currentId));
            }
            if (win.settingsNav.settingsSub)
                out.push(win.settingsNav.settingsSub);
            return out;
        }
        if (hasHome)
            out.push(homeLabel);
        if (atHome)
            return out;
        const s = sectionFor(currentId);
        if (currentId === "account")
            out.push(labelOf("account"));
        else if (s) {
            out.push(s.label);
            if (s.pages[0] !== currentId)
                out.push(labelOf(currentId));
        } else
            out.push(labelOf(currentId));
        if (win.settingsNav.settingsSub)
            out.push(win.settingsNav.settingsSub);
        return out;
    }
    // a crumb clicked: up to that level (the home, the section's first page, the page)
    function crumbClicked(index) {
        if (fluent) {
            const c = sectionFor(currentId) || navSectionOf(currentId);
            if (index === 0 && c && c.pages.length > 1 && !currentId.startsWith("cat:"))
                openSection(c);
            else
                win.settingsNav.settingsSub = "";
            return;
        }
        const at = hasHome ? index - 1 : index;
        if (at < 0)
            return goHome();
        const s = sectionFor(currentId);
        if (at === 0 && s)
            openSection(s);
        else
            win.settingsNav.settingsSub = "";
    }

    // ---- search (services/SettingsSearch) ----
    property string query: ""
    property int sel: 0
    property var results: []
    // ---- what was searched before: a click into the empty field shows it (not the focus the
    // window gives the field when it opens); a query typed by hand and opened is remembered
    readonly property var history: Config.settingsUi.searchHistory || []
    property bool historyAsked: false
    property bool typed: false              // the query was typed (not put there by a script)
    property int hsel: -1
    readonly property bool showHistory: historyAsked && searchFocused && query.trim() === "" && history.length > 0
    // the results' place is taken: by what the query finds, or by the history
    readonly property bool searching: query.trim() !== "" || showHistory
    onShowHistoryChanged: hsel = -1
    onSearchFocusedChanged: if (!searchFocused)
        historyAsked = false
    function remember(q, r) {
        const h = history.filter(x => x.q.toLowerCase() !== q.toLowerCase());
        Config.settingsUi.searchHistory = [{
                "q": q,
                "title": r.title || "",
                "page": r.page || "",
                "icon": r.icon || ""
            }].concat(h).slice(0, 12);
    }
    function forget(q) {
        Config.settingsUi.searchHistory = history.filter(x => x.q !== q);
    }
    function useHistory(item) {
        if (!item)
            return;
        setQuery(item.q);
        typed = true;
    }
    onQueryChanged: {
        if (!query.trim())
            results = [];
        searchTimer.restart();
        if (query.trim().length >= 3)
            missTimer.restart();
        else
            missTimer.stop();
    }
    // one frame: keys typed together are searched once (a search takes ~1 ms)
    Timer {
        id: searchTimer
        interval: 16
        onTriggered: win.results = win.query.trim() ? SettingsSearch.search(win.query, 14) : []
    }
    Connections {
        target: SettingsSearch
        function onDocsChanged() {
            if (win.query.trim())
                searchTimer.restart();
        }
    }
    readonly property string ghost: query ? SettingsSearch.complete(query) : ""
    property var pendingTarget: null
    Binding {
        target: SettingsSearch
        property: "pageInfo"
        // kept when the window goes (warmed behind Start, it goes 3 min later): restored, the
        // search lost every page and built its index again (~0.2 s frozen) on each warm-up
        restoreMode: Binding.RestoreNone
        value: {
            const m = {};
            for (const p of win.allPages) {
                const s = win.sectionFor(p.id);
                m[p.id] = {
                    "label": s && s.pages[0] !== p.id ? s.label + " › " + p.label : p.label,
                    "icon": p.icon
                };
            }
            return m;
        }
    }
    // `angelos settingsQuery "…"`: type into the search box (scripts, previews)
    function setQuery(t) {
        searchInput.text = t;
        query = t;
        sel = 0;
        typed = false;
        searchInput.focusField();
    }
    // asked = opened on purpose (Ctrl+F, the search button, «Найти»): the history shows at once;
    // the focus the window gives the field when it opens leaves the page in sight
    function focusSearch(asked) {
        if (asked === true)
            historyAsked = true;
        if (win.p5 && p5Loader.item) {
            p5Loader.item.forceActiveFocus();
            if (asked === true)
                p5Loader.item.searchFocus = true;
            return;
        }
        if (win.settingsNav.settingsOpen) {
            if (asked === true && viewItem && viewItem.revealSearch)
                viewItem.revealSearch();
            searchInput.focusField();
        }
    }
    function acceptGhost() {
        if (!ghost)
            return false;
        searchInput.text = query + ghost;
        query = searchInput.text;
        sel = 0;
        return true;
    }
    function openResult(r) {
        if (!r)
            return;
        if (typed && query.trim())
            remember(query.trim(), r);
        typed = false;
        historyAsked = false;
        pendingTarget = r.kind === "page" ? null : r;
        query = "";
        searchInput.text = "";
        if (win.settingsNav.settingsPage === r.page)
            targetTimer.restart();
        else
            win.settingsNav.settingsPage = r.page;
        if (r.kind === "page")
            win.settingsNav.settingsSub = "";
        if (viewItem && viewItem.narrow && viewItem.revealSearch)
            focusNav();
    }
    // the found setting: on the page (a visible one) or anywhere in it (`any`)
    function findItem(item, r, any) {
        if (!item || (!any && !item.visible))
            return null;
        if (r.kind === "row" && item.label === r.target && item.hint !== undefined)
            return item;
        if (r.kind === "group" && (r.name ? item.name === r.name : item.title === r.target) && item.spacing !== undefined)
            return item;
        if (r.kind === "name" && item.name === r.target && item.advanced !== undefined)
            return item;
        for (const c of item.children) {
            const f = findItem(c, r, any);
            if (f)
                return f;
        }
        return null;
    }
    function groupOf(item) {
        for (let p = item; p; p = p.parent)
            if (p.advanced !== undefined && p.title !== undefined)
                return p;
        return null;
    }
    // scroll the page to the found setting and flash it; one in a sub-page opens it first
    function showTarget() {
        const r = pendingTarget;
        pendingTarget = null;
        if (win.p5) {
            if (p5Loader.item)
                p5Loader.item.showTarget(r);
            return;
        }
        const pg = shownPage.item;
        if (!r || !pg || !pg.flick)
            return;
        const groupHint = {
            "kind": "group",
            "target": String(r.crumb).split(" › ").slice(-1)[0] || ""
        };
        let it = findItem(pg.flick.contentItem, r, false) || (r.kind === "row" ? findItem(pg.flick.contentItem, groupHint, false) : null);
        if (!it) {
            // a group left out of this part (its file is loaded for other groups) doesn't count
            const anyHit = findItem(pg.flick.contentItem, r, true) || (r.kind === "row" ? findItem(pg.flick.contentItem, groupHint, true) : null);
            const anyGroup = anyHit ? groupOf(anyHit) : null;
            const hidden = anyGroup && anyGroup.leftOut ? null : anyHit;
            const g = hidden ? anyGroup : null;
            // under «Ещё…» (ComposedPage): open it, the parts load, then look again
            if (!hidden && pg.hasMore && !pg.moreOpen && !r.moreOpened) {
                pg.openMore();
                pendingTarget = Object.assign({}, r, {
                    "moreOpened": true
                });
                targetTimer.restart();
                return;
            }
            if (g && g.advanced && !r.opened && win.settingsNav.settingsSub !== g.title) {
                win.settingsNav.settingsSub = g.title;
                pendingTarget = Object.assign({}, r, {
                    "opened": true
                });
                targetTimer.restart();
            }
            return;
        }
        // a folded card (Golden Gate) a link leads to: open, its rows are what was asked for
        if (it.folded === true)
            it.unfolded = true;
        const y = it.mapToItem(pg.flick.contentItem, 0, 0).y;
        pg.scrollBy(Math.max(0, y - Theme.u * 8) - pg.flick.contentY);
        flashComp.createObject(it);
    }
    Timer {
        id: targetTimer
        interval: 80
        onTriggered: win.showTarget()
    }
    Component {
        id: flashComp
        Rectangle {
            id: flash
            anchors.fill: parent
            anchors.margins: -Theme.u * 2
            z: 100
            color: Qt.alpha(Serp.on ? Serp.accent : Theme.accent, 0.12)  // serp-skin
            radius: Serp.on ? Serp.radius : 0  // serp-skin
            border.width: Math.max(2, Theme.u)
            border.color: Serp.on ? Serp.accent : Theme.accent  // serp-skin
            SequentialAnimation on opacity {
                running: true
                PauseAnimation {
                    duration: Motion.ms(900)
                }
                NumberAnimation {
                    to: 0
                    duration: Motion.ms(900)
                }
                ScriptAction {
                    script: flash.destroy()
                }
            }
        }
    }

    // ---- the keyboard ----
    // the view's navigation (the sections, the icons, the tabs, the tiles) takes the arrows
    // while this has the focus: ↓ from an empty search field, or a click into it
    readonly property bool navActive: navFocus.activeFocus
    function focusNav() {
        if (desktop10 && viewItem)
            viewItem.focusNavigation();
        else
            navFocus.forceActiveFocus();
    }
    function navKey(e) {
        if (viewItem && viewItem.navKey && viewItem.navKey(e))
            return true;
        if (e.key === Qt.Key_Escape) {
            if (!goUp())
                focusSearch();
            return true;
        }
        if (e.key === Qt.Key_Backspace)
            return goUp() || true;
        if (e.text && e.text.length === 1 && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            // typing searches
            searchInput.text = searchInput.text + e.text;
            query = searchInput.text;
            sel = 0;
            searchInput.focusField();
            return true;
        }
        return false;
    }
    // `angelos settingsKey …` (dev): the same, without a real key press
    function navKeyForTest(key) {
        return navKey({
            "key": key,
            "text": "",
            "modifiers": 0
        });
    }
    Item {
        id: navFocus
        Keys.onPressed: e => {
            if (win.navKey(e))
                e.accepted = true;
        }
    }
    Shortcut {
        sequences: ["Ctrl+F", "Ctrl+K"]
        onActivated: win.focusSearch(true)
    }
    // one more window, on the same page (Ctrl+W closes this one)
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: win.openNew()
    }
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: win.settingsNav.settingsOpen = false
    }
    // Ctrl+Z: the last change of a setting goes back (Config.undo)
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: Config.canUndo
        onActivated: Config.undo()
    }
    // ◀ ▶ from the keyboard too, like Finder (Ctrl+[ / Ctrl+], Alt+← / Alt+→)
    Shortcut {
        sequences: ["Ctrl+[", "Alt+Left"]
        onActivated: win.back()
    }
    Shortcut {
        sequences: ["Ctrl+]", "Alt+Right"]
        onActivated: win.forward()
    }
    Shortcut {
        sequence: "Alt+Up"
        onActivated: win.goUp()
    }
    Shortcut {
        sequence: "Alt+Home"
        onActivated: win.goHome()
    }
    Shortcut {
        sequence: "Ctrl+PgDown"
        onActivated: win.navSection(1)
    }
    Shortcut {
        sequence: "Ctrl+PgUp"
        onActivated: win.navSection(-1)
    }
    Shortcut {
        sequence: "Ctrl+Tab"
        onActivated: win.navPage(1)
    }
    Shortcut {
        sequences: ["Ctrl+Shift+Tab", "Ctrl+Backtab"]
        onActivated: win.navPage(-1)
    }

    // ---- the grimoire: the book's cover (and, for the sidebar, its spread) ----
    GrimoireBook {
        id: book
        anchors.fill: parent
        view: win
        visible: win.grimoire
        spread: win.spread
    }
    // …or the circle's own dress round one page
    Loader {
        id: dressLoader
        anchors.fill: parent
        active: win.dressed
        function load() {
            if (win.dressed)
                setSource(Qt.resolvedUrl("dresses/" + win.dressId.charAt(0).toUpperCase() + win.dressId.slice(1) + "Dress.qml"), {
                    "view": win
                });
        }
        Component.onCompleted: load()
        Connections {
            target: win
            function onDressIdChanged() {
                dressLoader.load();
            }
        }
    }
    // the grimoire (or the dress) re-inks what it shows on its paper
    readonly property var inkSource: dressed && dressLoader.item ? dressLoader.item : book
    Component {
        id: inkFx
        ShaderEffect {
            fragmentShader: Qt.resolvedUrl("../../shaders/grimoire.frag.qsb")
            property color paper: win.inkSource.paper
            property color ink: win.inkSource.ink
            property color redInk: win.inkSource.redInk
            property real invert: Theme.dark ? 1 : 0
        }
    }

    // the Golden Gate skin: a Mac window — niri rounds and shadows it (templates/niri-mac.kdl), the
    // view draws the traffic lights and the toolbar
    Rectangle {
        id: macFrame
        visible: win.mac
        anchors.fill: parent
        color: win.viewId === "serp" ? "transparent" : GoldenGate.contentBg  // serp-skin: SerpView draws its own card
        Item {
            id: macHost
            anchors.fill: parent
        }
    }
    PxWindow {
        id: pxFrame
        visible: !win.hellDress && !win.mac && !win.p5 && !win.desktop10
        anchors.fill: parent
        anchors.rightMargin: Config.appearance.shadows ? Theme.u * 2 : 0
        anchors.bottomMargin: Config.appearance.shadows ? Theme.u * 2 : 0
        // Settings have one look of their own: the desktop skins (Windose, Stream) don't dress it
        skin: ""
        title: "angelOS · " + (win.currentPage ? win.currentPage.label : I18n.t("Настройки", "Settings"))
        icon: win.atHome ? "gear" : win.currentPage ? win.currentPage.icon : "gear"
        minimizable: false
        maximizable: true
        onCloseClicked: win.settingsNav.settingsOpen = false
        onMaximizeClicked: if (win.hostWindow)
            win.hostWindow.maximized = !win.hostWindow.maximized
        onTitlePressed: if (win.hostWindow)
            win.hostWindow.startSystemMove()
        bodyPadding: Theme.u * 4

        Item {
            id: viewHost
            anchors.fill: parent
        }

        // resize grip
        PxIcon {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: -Theme.u * 3
            name: "sparkle"
            fill: Theme.textDim
            MouseArea {
                anchors.fill: parent
                anchors.margins: -Theme.u * 3
                cursorShape: Qt.SizeFDiagCursor
                onPressed: if (win.hostWindow)
                    win.hostWindow.startSystemResize(Edges.Bottom | Edges.Right)
            }
        }
    }

    // the chosen view; in the grimoire's spread its place is taken by the book
    Item {
        id: offstage
        visible: false
    }
    Loader {
        id: viewLoader
        active: !win.p5
        parent: win.desktop10 ? win : win.mac ? macHost : !win.hellDress ? viewHost : win.spread ? offstage : win.dressed ? (dressLoader.item ? dressLoader.item.viewSlot : offstage) : book.viewSlot
        anchors.fill: parent
        layer.enabled: (win.grimoire && !win.spread) || win.dressed
        layer.effect: inkFx
        function load() {
            const v = win.desktop10 ? {
                "file": "Desktop10View.qml"
            } : win.viewId === "serp" ? {  // serp-skin
                "file": "SerpView.qml"
            } : win.viewId === "mac" ? {
                "file": "MacView.qml"
            } : win.views.find(x => x.id === win.viewId) || win.views[0];
            setSource(Qt.resolvedUrl("views/" + v.file), {
                "view": win
            });
        }
        Component.onCompleted: load()
        Connections {
            target: win
            function onViewIdChanged() {
                viewLoader.load();
            }
        }
    }

    // the P5 window in place of the frame and the view
    Loader {
        id: p5Loader
        anchors.fill: parent
        active: win.p5
        focus: win.p5
        sourceComponent: P5View {
            view: win
            overDesk: win.overDesk
            leaving: win.leaving
            frozen: win.frozen
            onGoneOut: win.goneOut()
            focus: true
        }
    }

    // ---- the pages kept built: Home and the three opened most (Config.settingsUi.usage). Each is made
    // the first time it is shown and after that only hidden and shown again — going back to one is
    // instant (any other page is built anew each time: ~50–600 ms). A hidden one stops its
    // previews (they run while visible). Only the main window keeps them.
    readonly property string keptKey: main ? ["tree:main"].concat(frequent(3).map(p => "tree:" + p.id)).sort().join(",") : ""
    readonly property var keptWants: keptKey ? keptKey.split(",") : []
    property var keptLoaders: ({})
    // the loader of the page on view: a kept one, or the one for every other page
    readonly property var shownPage: keptLoaders[page.want] || page
    Instantiator {
        model: win.keptWants
        delegate: Loader {
            id: kept
            required property string modelData
            required property int index
            readonly property bool current: page.want === modelData
            property bool seen: current
            // the window built ahead builds them too, one a second and a half (no CPU spike)
            Timer {
                running: Shell.settingsWarm && !kept.seen
                interval: 1500 * (kept.index + 1)
                onTriggered: kept.seen = true
            }
            onCurrentChanged: if (current) {
                seen = true;
                if (status === Loader.Ready && win.pendingTarget)
                    targetTimer.restart();
            }
            parent: page.parent
            // a hidden one keeps its size: resizing the window doesn't lay out every kept page again, only the one on view
            // (its own condition, not `visible`: that follows the parent's and made a binding loop)
            anchors.fill: current && !win.atHome ? parent : undefined
            layer.enabled: win.spread
            layer.effect: inkFx
            visible: current && !win.atHome
            // built ahead (not on view): over several frames — built at once it froze the whole
            // shell for ~270 ms each (bar, wallpaper, Halo), out of nowhere. On view: at once
            asynchronous: !current
            active: !win.p5 && seen && (win.hostWindow ? win.hostWindow.visible || Shell.settingsWarm : true)
            onLoaded: if (current && win.pendingTarget)
                targetTimer.restart()
            Component.onCompleted: setSource(Qt.resolvedUrl("ComposedPage.qml"), {
                "pageKey": modelData.slice(5)
            })
        }
        onObjectAdded: (i, o) => {
            const m = Object.assign({}, win.keptLoaders);
            m[o.modelData] = o;
            win.keptLoaders = m;
        }
        onObjectRemoved: (i, o) => {
            const m = Object.assign({}, win.keptLoaders);
            if (m[o.modelData] === o)
                delete m[o.modelData];
            win.keptLoaders = m;
        }
    }

    // ---- what every view shares: one search field, one results list, one page ----
    readonly property int searchFieldHeight: searchInput.implicitHeight
    readonly property bool searchFocused: searchInput.input.activeFocus
    Item {
        id: searchArea
        parent: win.spread ? book.fieldSlot : win.viewItem && win.viewItem.searchSlot ? win.viewItem.searchSlot : offstage
        anchors.fill: parent
        z: 5
        layer.enabled: win.spread
        layer.effect: inkFx

        PxField {
            id: searchInput
            keepFocus: true
            desktop10Search: win.desktop10
            width: parent.width
            kind: win.viewItem && win.viewItem.searchBig ? "title" : "body"
            icon: "search"
            placeholder: win.viewId === "win11" || win.desktop10 ? I18n.t("Поиск настроек", "Search settings")
                : win.viewItem && win.viewItem.searchBig ? I18n.t("Что настроить?", "What would you like to change?") : I18n.t("Поиск", "Search")
            onEdited: {
                win.query = text;
                win.sel = 0;
                win.typed = true;
            }
            onAccepted: {
                if (win.showHistory && win.hsel >= 0)
                    win.useHistory(win.history[win.hsel]);
                else
                    win.openResult(win.results[Math.min(win.sel, win.results.length - 1)]);
            }
            onKeyPressed: e => {
                // the field keeps the focus, so Ctrl+Z came here and never reached the Undo
                // shortcut below (#93): with nothing typed it is the settings' Undo
                if (e.matches(StandardKey.Undo) && searchInput.text === "") {
                    Config.undo();
                    e.accepted = true;
                } else if (e.key === Qt.Key_Tab || (e.key === Qt.Key_Right && searchInput.input.cursorPosition === searchInput.text.length)) {
                    if (win.acceptGhost())
                        e.accepted = true;
                    else if (win.desktop10 && e.key === Qt.Key_Tab && !win.searching) {
                        win.focusNav();
                        e.accepted = true;
                    }
                } else if (e.key === Qt.Key_Down) {
                    // results first; the history when it is open; with nothing typed ↓ walks the view's navigation
                    if (win.showHistory)
                        win.hsel = Math.min(win.history.length - 1, win.hsel + 1);
                    else if (win.query.trim() === "")
                        win.focusNav();
                    else
                        win.sel = Math.min(win.results.length - 1, win.sel + 1);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Up) {
                    if (win.showHistory)
                        win.hsel = Math.max(-1, win.hsel - 1);
                    else
                        win.sel = Math.max(0, win.sel - 1);
                    e.accepted = true;
                } else if (e.key === Qt.Key_Escape && searchInput.text !== "") {
                    searchInput.text = "";
                    win.query = "";
                    e.accepted = true;
                } else if (e.key === Qt.Key_Escape && win.showHistory) {
                    win.historyAsked = false;
                    e.accepted = true;
                } else if (e.key === Qt.Key_Escape && win.viewItem && win.viewItem.narrow && win.viewItem.revealSearch) {
                    win.focusNav();
                    e.accepted = true;
                }
            }
            // a click into the field (the press goes on to it): the history may show
            MouseArea {
                anchors.fill: parent
                z: 10
                cursorShape: Qt.IBeamCursor
                onPressed: m => {
                    win.historyAsked = true;
                    m.accepted = false;
                }
            }
            // the rest of the suggested word, dimmed after the caret: "Bl" → "ur"
            PxText {
                visible: win.ghost !== "" && searchInput.input.activeFocus && searchInput.input.contentWidth + implicitWidth < searchInput.input.width
                x: searchInput.input.x + searchInput.input.contentWidth
                anchors.verticalCenter: parent.verticalCenter
                text: win.ghost
                font: searchInput.input.font
                color: Theme.textDim
                opacity: 0.8
            }
        }
        PxText {
            visible: win.ghost !== "" && searchInput.input.activeFocus
            anchors.top: searchInput.bottom
            anchors.right: searchInput.right
            anchors.topMargin: Theme.u
            text: "Tab ↹ " + searchInput.text + win.ghost
            kind: "tiny"
            dim: true
            width: searchInput.width
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
        }
    }

    // results: wherever the view puts them, while there is a query
    Item {
        id: resultsArea
        parent: win.spread ? book.resultsSlot : win.viewItem && win.viewItem.resultsSlot ? win.viewItem.resultsSlot : offstage
        anchors.fill: parent
        visible: win.searching
        z: 5
        layer.enabled: win.spread
        layer.effect: inkFx
        Rectangle {
            visible: win.spread
            anchors.fill: parent
            color: Theme.face
        }
        PxScroll {
            id: resultsBox
            reserveScrollbar: win.pixelLayout
            anchors.fill: parent
            contentHeight: resultCol.implicitHeight
            Column {
                id: resultCol
                width: parent.width
                spacing: Theme.u
                // what was searched before (a click into the empty field)
                Item {
                    visible: win.showHistory
                    width: parent.width
                    height: histHead.implicitHeight + Theme.u * 2
                    PxText {
                        id: histHead
                        x: Theme.u * 3
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.t("Недавно искал", "Recent searches")
                        kind: "tiny"
                        dim: true
                    }
                    PxButton {
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.u * 3
                        anchors.verticalCenter: parent.verticalCenter
                        compact: true
                        flat: true
                        text: I18n.t("Очистить", "Clear")
                        onClicked: Config.settingsUi.searchHistory = []
                    }
                }
                Repeater {
                    model: win.showHistory ? win.history : []
                    Rectangle {
                        id: hist
                        required property var modelData
                        required property int index
                        readonly property bool picked: win.hsel === index
                        width: resultCol.width
                        height: histRow.implicitHeight + Theme.u * 4
                        color: Serp.on ? (picked ? Serp.selected : hm.containsMouse ? Serp.hover : "transparent") : picked ? Theme.select : hm.containsMouse ? Theme.mix(Theme.face, Theme.accent, 0.15) : "transparent"  // serp-skin
                        radius: Serp.on ? Serp.radiusSmall : 0  // serp-skin
                        MouseArea {
                            id: hm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.useHistory(hist.modelData)
                        }
                        Row {
                            id: histRow
                            x: Theme.u * 3
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.u * 3
                            PxIcon {
                                name: "clock"
                                anchors.verticalCenter: parent.verticalCenter
                                ink: Serp.on ? (hist.picked ? Serp.accent : Serp.subtext0) : hist.picked ? Theme.selectText : (Theme.dark ? Theme.text : Theme.edge)  // serp-skin
                            }
                            Column {
                                width: hist.width - Theme.u * 20 - histX.width
                                PxText {
                                    width: parent.width
                                    text: hist.modelData.q
                                    elide: Text.ElideRight
                                    color: Serp.on ? (hist.picked ? Serp.accent : Serp.text) : hist.picked ? Theme.selectText : Theme.text  // serp-skin
                                }
                                PxText {
                                    visible: text !== ""
                                    width: parent.width
                                    text: hist.modelData.title ? "→ " + hist.modelData.title : ""
                                    kind: "tiny"
                                    elide: Text.ElideRight
                                    color: Serp.on ? Serp.subtext0 : hist.picked ? Theme.selectText : Theme.textDim  // serp-skin
                                }
                            }
                            PxButton {
                                id: histX
                                anchors.verticalCenter: parent.verticalCenter
                                compact: true
                                flat: true
                                text: "✕"
                                onClicked: win.forget(hist.modelData.q)
                            }
                        }
                    }
                }
                PxText {
                    visible: win.results.length === 0 && win.query.trim() !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: SettingsSearch.loaded ? I18n.t("Ничего не нашлось. Попробуй другое слово — «экран», «прозрачность», «хоткеи»… или спроси ангела.", "Nothing found. Try another word — “display”, “transparency”, “hotkeys”… or ask the angel.") : "…"
                    dim: true
                    leftPadding: Theme.u * 3
                }
                // nothing found: ask her (she knows the settings and more), and the miss is noted
                PxButton {
                    visible: win.results.length === 0 && win.query.trim() !== "" && SettingsSearch.loaded && Angel.shown
                    x: Theme.u * 3
                    compact: true
                    icon: "chat"
                    text: (Angel.demon ? I18n.t("Спросить демоницу: «", "Ask the demon: “") : I18n.t("Спросить ангела: «", "Ask the angel: “")) + win.query.trim() + I18n.t("»", "”")
                    onClicked: {
                        const q = win.query.trim();
                        win.setQuery("");
                        Angel.answer(q);
                    }
                }
                Timer {
                    // a query that found nothing and stayed for a while is a miss worth noting
                    id: missTimer
                    interval: 1500
                    onTriggered: if (win.results.length === 0 && SettingsSearch.loaded)
                        SettingsSearch.logMiss(win.query)
                }
                Repeater {
                    model: win.results
                    Rectangle {
                        id: res
                        required property var modelData
                        required property int index
                        readonly property bool picked: win.sel === index
                        width: resultCol.width
                        height: resRow.implicitHeight + Theme.u * 4
                        color: Serp.on ? (picked ? Serp.selected : rm.containsMouse ? Serp.hover : "transparent") : picked ? Theme.select : rm.containsMouse ? Theme.mix(Theme.face, Theme.accent, 0.15) : "transparent"  // serp-skin
                        radius: Serp.on ? Serp.radiusSmall : 0  // serp-skin
                        Row {
                            id: resRow
                            x: Theme.u * 3
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.u * 3
                            PxIcon {
                                name: res.modelData.icon || "gear"
                                anchors.verticalCenter: parent.verticalCenter
                                ink: Serp.on ? (res.picked ? Serp.accent : Serp.subtext0) : res.picked ? Theme.selectText : (Theme.dark ? Theme.text : Theme.edge)  // serp-skin
                            }
                            Column {
                                width: res.width - Theme.u * 20 - (resToggle.visible ? resToggle.width + Theme.u * 4 : 0)
                                PxText {
                                    width: parent.width
                                    text: res.modelData.title
                                    elide: Text.ElideRight
                                    font.bold: res.modelData.kind === "page"
                                    color: Serp.on ? (res.picked ? Serp.accent : Serp.text) : res.picked ? Theme.selectText : Theme.text  // serp-skin
                                }
                                // where it is; found through a concept («рулетка») says so first
                                PxText {
                                    visible: text !== ""
                                    width: parent.width
                                    text: (res.modelData.related ? "≈ " + res.modelData.related + (res.modelData.crumb || res.modelData.hint ? "  ·  " : "") : "") + (res.modelData.crumb || res.modelData.hint)
                                    kind: "tiny"
                                    elide: Text.ElideRight
                                    color: Serp.on ? Serp.subtext0 : res.picked ? Theme.selectText : Theme.textDim  // serp-skin
                                }
                            }
                        }
                        MouseArea {
                            id: rm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: win.sel = res.index
                            onClicked: win.openResult(res.modelData)
                        }
                        // a plain switch: flipped right in the results, the page stays where it is
                        PxToggle {
                            id: resToggle
                            readonly property var key: res.modelData.toggle ? String(res.modelData.toggle).split(".") : []
                            visible: key.length === 2 && !!Config[key[0]]
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.u * 4
                            anchors.verticalCenter: parent.verticalCenter
                            checked: visible && !!Config[key[0]][key[1]]
                            onToggled: v => Config[key[0]][key[1]] = v
                        }
                    }
                }
            }
        }
    }

    // the page itself
    Loader {
        id: page
        parent: win.spread ? book.pageSlot : win.viewItem && win.viewItem.pageSlot ? win.viewItem.pageSlot : offstage
        anchors.fill: parent
        layer.enabled: win.spread
        layer.effect: inkFx
        visible: !win.atHome
        // a kept page (above) is shown by its own loader; the main window built ahead
        // (Shell.settingsWarm) keeps its page while hidden
        active: !win.p5 && !win.keptWants.includes(want) && (win.hostWindow ? win.hostWindow.visible || (win.main && Shell.settingsWarm) : true)
        onLoaded: if (win.pendingTarget)
            targetTimer.restart()
        // the page to show: a page of the tree is put together (ComposedPage) — the same file
        // for every one of them, so it is loaded anew with its key whenever the page changes
        readonly property string want: {
            const id = win.settingsNav.settingsPage;
            // Home: MainPage, the flat list's first section
            if (id === "home" || id === "more")
                return "tree:main";
            if (id.startsWith("plugin:"))
                return "pages/PluginSettingsPage.qml";
            if (id.startsWith("cat:"))
                return id;
            if (id === "dotfiles" && !Owner.enabled)
                return "tree:" + SettingsTree.accountPage;
            return "tree:" + (win.allPages.find(p => p.id === id) ? id : SettingsTree.accountPage);
        }
        onWantChanged: reload()
        Component.onCompleted: reload()
        function reload() {
            if (want.startsWith("tree:"))
                setSource(Qt.resolvedUrl("ComposedPage.qml"), {
                    "pageKey": want.slice(5)
                });
            else if (want.startsWith("cat:"))
                setSource(Qt.resolvedUrl("CategoryPage.qml"), {
                    "categoryId": want.slice(4)
                });
            else
                source = want;
        }
    }
}
