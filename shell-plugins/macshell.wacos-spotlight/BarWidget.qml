import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "macshell.wacos-spotlight"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property string initialTab: "all"
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() {
    if (panelLoader.item) panelLoader.item.open(root.initialTab)
  }

  function openTab(tabName) {
    var target = String(tabName || "all").toLowerCase()
    if (panelLoader.item) panelLoader.item.open(target)
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    if (panelLoader.item) panelLoader.item.toggle()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    if (root.popupOpen && !target.opened) target.open(root.initialTab)
  }

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()
  onPopupOpenChanged: {
    if (popupOpen && !opened) open()
    else if (!popupOpen && opened) close()
  }
  onInitialTabChanged: {
    if (opened && panelLoader.item && typeof panelLoader.item.setActiveTab === "function") {
      panelLoader.item.setActiveTab(initialTab)
    }
  }

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  ShellIpc {
    target: "macshell.wacos-spotlight"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function openTab(tabName: string): void { root.openTab(tabName) }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0349}"
    tooltipText: strings.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.togglePanel()
      }
    }
  }
}
