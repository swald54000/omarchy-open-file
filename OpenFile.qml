import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Search.js" as Recherche

// Panneau « Ouvrir un fichier » : recherche dans tous les fichiers du dossier personnel, liste
// à gauche, aperçu à droite. La liste, les miniatures et l'ouverture passent par le script
// open-file.sh, l'index du contenu par index.sh ; le filtre et le classement sont dans
// Search.js.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string maison: Quickshell.env("HOME")
  readonly property string script: decodeURIComponent(Qt.resolvedUrl("open-file.sh").toString().replace(/^file:\/\//, ""))
  readonly property string scriptIndex: decodeURIComponent(Qt.resolvedUrl("index.sh").toString().replace(/^file:\/\//, ""))
  readonly property int limite: 200
  // Lignes d'un fichier Markdown montrées dans le volet d'aperçu.
  readonly property int lignesApercu: 80

  property bool opened: false
  // Dernière position connue du pointeur dans la liste ; -1 tant qu'il n'y a pas bougé
  // depuis l'ouverture.
  property real pointeurX: -1
  property real pointeurY: -1
  property string filterText: ""
  property int selectedIndex: 0

  // Tous les fichiers (relus à chaque ouverture), puis ceux que la recherche garde.
  property var entrees: []
  property bool listeLue: false
  property var lignes: []
  property int total: 0
  // Scores d'usage (fichiers déjà ouverts d'ici) et entrées rangées par clé, pour l'index.
  property var scores: ({})
  property var parCle: ({})
  // Recherche dans le contenu : elle suit la frappe avec un court délai et ajoute ses
  // résultats après ceux trouvés par leur nom. contenuPour est la recherche en cours de
  // traitement ; restants, le nombre de fichiers que l'index n'a pas encore lus.
  property string contenuPour: ""
  property bool contenuEnAttente: false
  property int restants: 0
  readonly property bool contenuEnCours: delaiContenu.running || contenu.running
  readonly property var selection: selectedIndex >= 0 && selectedIndex < lignes.length ? lignes[selectedIndex] : null
  readonly property string cheminSelection: selection ? Recherche.chemin(selection, maison) : ""
  readonly property string genreSelection: selection ? Recherche.genre(selection.nom) : "autre"

  // Miniature du fichier sélectionné : vide tant qu'elle n'est pas prête ou s'il n'y en a pas.
  property string apercuSource: ""
  property string apercuPour: ""
  property bool apercuEnAttente: false
  // Texte mis en forme du fichier Markdown sélectionné : vide tant qu'il n'est pas lu.
  property string texteApercu: ""
  property string textePour: ""
  property bool texteEnAttente: false
  readonly property bool selectionEnTexte: selection !== null && Recherche.aTexte(selection.nom)
  // Vidéo ou morceau lu dans le volet d'aperçu : vide tant que Tab ne l'a pas demandé.
  property string lecturePour: ""
  property string lectureGenre: ""
  readonly property bool videoEnLecture: genreSelection === "video" && lecteur.item !== null && lecteur.item.enLecture
  readonly property bool audioEnLecture: genreSelection === "audio" && lecteur.item !== null && lecteur.item.enLecture
  // Menu d'actions (Alt+Entrée) sur le fichier sélectionné.
  property bool menuOuvert: false
  property int menuIndex: 0
  readonly property var actionsSelection: Recherche.actions(genreSelection)
  // Action IA en attente de confirmation (fichier venu des téléchargements), sinon vide.
  property string confirmationPour: ""
  // Dossier de téléchargements noté « ~/… », relu à chaque ouverture (xdg-user-dir).
  property string dossierTelechargements: "~/Downloads"

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int contentSpacing: Style.spacing.md
  property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int rowHeight: Style.font.title + Style.font.body + Style.spacing.controlPaddingY * 2 + Style.space(6)
  property int cardWidth: Math.min(Style.space(1040), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(620), panel.height - Style.gapsOut * 2)

  // Texte de recherche demandé à l'ouverture ({"recherche": "…"} dans l'appel du shell),
  // ou rien.
  function rechercheDemandee(payloadJson) {
    try {
      var demande = JSON.parse(payloadJson || "{}")
      return demande && typeof demande.recherche === "string" ? demande.recherche : ""
    } catch (e) {
      return ""
    }
  }

  function open(payloadJson) {
    root.opened = true
    root.filterText = root.rechercheDemandee(payloadJson)
    // L'état de l'indexation date de la dernière recherche : il est redemandé avec la suivante.
    root.restants = 0
    root.pointeurX = -1
    root.pointeurY = -1
    root.selectedIndex = 0
    root.rebuildDisplay()
    lecture.running = true
    lectureUsage.running = true
    lectureTelechargements.running = true
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    root.opened = false
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "swald.files")
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function charger(texte) {
    root.entrees = Recherche.lire(texte)
    root.parCle = Recherche.indexer(root.entrees)
    root.listeLue = true
    if (root.opened) root.rebuildDisplay()
    // L'index du contenu se met à jour derrière, sans retenir le panneau ; il peut finir
    // après sa fermeture.
    Quickshell.execDetached(["bash", root.scriptIndex, "--update"])
  }

  function chargerUsage(texte) {
    root.scores = Recherche.usage(texte, Math.floor(Date.now() / 1000), root.maison)
    if (root.opened && root.listeLue) root.rebuildDisplay()
  }

  function rebuildDisplay() {
    var resultat = Recherche.filtrer(root.entrees, root.filterText, root.limite, root.scores)
    root.lignes = resultat.lignes
    root.total = resultat.total

    displayModel.clear()
    for (var i = 0; i < resultat.lignes.length; i++) {
      var e = resultat.lignes[i]
      displayModel.append({ nom: e.nom, dossier: e.dossier, extrait: "", glyphe: Recherche.icone(Recherche.genre(e.nom)) })
    }

    if (selectedIndex >= displayModel.count) selectedIndex = Math.max(0, displayModel.count - 1)
    Qt.callLater(function() {
      if (displayModel.count > 0) resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    })
    root.demanderApercu()
    root.demanderContenu()
  }

  // La recherche dans le contenu attend une pause dans la frappe : le filtre par nom, lui,
  // répond à chaque lettre.
  function demanderContenu() {
    delaiContenu.stop()
    if (!root.opened || !root.listeLue || Recherche.motsContenu(root.filterText).length === 0) return
    delaiContenu.restart()
  }

  function lancerContenu() {
    var mots = Recherche.motsContenu(root.filterText)
    if (!root.opened || mots.length === 0) return
    if (contenu.running) {
      root.contenuEnAttente = true
      return
    }
    root.contenuEnAttente = false
    root.contenuPour = root.filterText
    contenu.command = ["bash", root.scriptIndex, "--search"].concat(mots)
    contenu.running = true
  }

  // Les fichiers trouvés par leur contenu s'ajoutent après les autres, sans toucher à la
  // sélection. Une réponse arrivée après un changement de recherche n'est pas affichée.
  function contenuRecu(texte) {
    if (!root.opened || root.contenuPour !== root.filterText) return
    var avant = root.lignes.length
    var resultat = Recherche.fusionner(root.lignes, texte, root.parCle, root.limite)
    root.restants = resultat.restants
    if (resultat.ajoutes === 0) return
    for (var i = avant; i < resultat.lignes.length; i++) {
      var e = resultat.lignes[i]
      displayModel.append({ nom: e.nom, dossier: e.dossier, extrait: e.extrait, glyphe: Recherche.icone(Recherche.genre(e.nom)) })
    }
    root.lignes = resultat.lignes
    root.total += resultat.ajoutes
  }

  function setFilter(nextFilter) {
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.rebuildDisplay()
  }

  function select(delta) {
    if (displayModel.count === 0) return
    var next = selectedIndex + delta
    if (Math.abs(delta) === 1) next = (next + displayModel.count) % displayModel.count
    else next = Math.max(0, Math.min(displayModel.count - 1, next))
    selectedIndex = next
    resultList.positionViewAtIndex(selectedIndex, ListView.Contain)
  }

  function activateIndex(index) {
    if (index < 0 || index >= root.lignes.length) return
    var chemin = Recherche.chemin(root.lignes[index], root.maison)
    root.dismiss()
    Quickshell.execDetached(["bash", root.script, "--open", chemin])
  }

  // Ouvre le gestionnaire de fichiers dans le dossier du fichier, sans ouvrir le fichier.
  function revealIndex(index) {
    if (index < 0 || index >= root.lignes.length) return
    var chemin = Recherche.chemin(root.lignes[index], root.maison)
    root.dismiss()
    Quickshell.execDetached(["bash", root.script, "--reveal", chemin])
  }

  // Ouvre le menu d'actions sur le fichier sélectionné.
  function ouvrirMenu() {
    if (!root.cheminSelection) return
    root.menuIndex = 0
    root.confirmationPour = ""
    root.menuOuvert = true
  }

  // Copie le chemin, ou confie le fichier à l'agent IA par défaut avec la consigne de l'action.
  // Une action IA sur un fichier des téléchargements passe d'abord par une confirmation ;
  // confirme vaut true quand elle vient de cette confirmation.
  function executerAction(id, confirme) {
    var chemin = root.cheminSelection
    if (!chemin || !id) return
    if (id !== "copier" && !confirme && Recherche.aConfirmer(root.selection.dossier, root.dossierTelechargements)) {
      root.confirmationPour = id
      root.menuOuvert = true
      return
    }
    root.confirmationPour = ""
    root.dismiss()
    if (id === "copier") Quickshell.execDetached(["bash", root.script, "--copy", chemin])
    else Quickshell.execDetached(["bash", root.script, "--ask", chemin, strings.t("prompt." + id)])
  }

  // Le menu porte sur un fichier : il se ferme dès que la sélection change.
  onCheminSelectionChanged: {
    root.menuOuvert = false
    root.confirmationPour = ""
    demanderApercu()
  }
  // Le panneau reste chargé une fois fermé : la lecture ne doit pas continuer derrière.
  onOpenedChanged: if (!opened) {
    delaiContenu.stop()
    root.menuOuvert = false
    root.confirmationPour = ""
    demanderApercu()
  }

  // L'aperçu suit la sélection avec un court délai : parcourir la liste au clavier ne lance
  // pas une miniature par ligne traversée.
  function demanderApercu() {
    root.apercuSource = ""
    root.texteApercu = ""
    root.lecturePour = ""
    delaiApercu.stop()
    if (!root.opened || !root.cheminSelection) return
    if (Recherche.aMiniature(root.genreSelection) || root.selectionEnTexte) delaiApercu.restart()
  }

  // Lance ou arrête la lecture de la vidéo ou du morceau sélectionné. Rien n'est lu sans
  // cette demande : le lecteur tourne dans le shell lui-même, hors de tout bac à sable, et
  // ne doit pas décoder un fichier que l'utilisateur n'a fait que survoler.
  function basculerLecture() {
    if (root.lecturePour !== "") {
      root.lecturePour = ""
    } else if (root.opened && root.cheminSelection && Recherche.seLit(root.genreSelection)) {
      root.lectureGenre = root.genreSelection
      root.lecturePour = root.cheminSelection
    }
  }

  function adresse(chemin) {
    return "file://" + String(chemin).split("/").map(encodeURIComponent).join("/")
  }

  // Lit le début du fichier Markdown sélectionné. Le fichier est seulement lu, par le script ;
  // Search.js en retire ensuite tout ce qui chargerait ou interpréterait autre chose que la
  // mise en forme (images, HTML).
  function lancerTexte() {
    if (lectureTexte.running) {
      root.texteEnAttente = true
      return
    }
    root.texteEnAttente = false
    root.textePour = root.cheminSelection
    lectureTexte.command = ["bash", root.script, "--text", root.textePour]
    lectureTexte.running = true
  }

  function texteRecu(texte) {
    if (root.opened && root.textePour === root.cheminSelection)
      root.texteApercu = Recherche.apercuMarkdown(texte, root.lignesApercu)
  }

  function lancerApercu() {
    if (!root.opened || !root.cheminSelection) return
    if (root.selectionEnTexte) {
      root.lancerTexte()
      return
    }
    if (!Recherche.aMiniature(root.genreSelection)) return
    if (miniature.running) {
      root.apercuEnAttente = true
      return
    }
    root.apercuEnAttente = false
    root.apercuPour = root.cheminSelection
    miniature.command = ["bash", root.script, "--preview", root.apercuPour]
    miniature.running = true
  }

  // Une miniature arrivée après un changement de sélection n'est pas affichée.
  function apercuRecu(texte) {
    var chemin = String(texte || "").split("\n")[0]
    if (root.apercuPour === root.cheminSelection && chemin.charAt(0) === "/")
      root.apercuSource = root.adresse(chemin)
  }

  function dateLisible(secondes) {
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(secondes * 1000), "d MMM yyyy, HH:mm")
  }

  // « 1 fichier », « 37 fichiers », « 200 sur 14 431 fichiers », dans la langue d'Omarchy.
  function decompte(affiches, total) {
    if (total === 0) return strings.t("count.none")
    if (affiches < total)
      return strings.t("count.partial").arg(Commons.I18n.formatNumber(affiches, 0)).arg(Commons.I18n.formatNumber(total, 0))
    return strings.tn("count.files", total).arg(Commons.I18n.formatNumber(total, 0))
  }

  // « · indexation : 312 fichiers restants » tant que l'index du contenu n'a pas tout lu.
  function indexation(restants) {
    if (restants <= 0) return ""
    return "  ·  " + strings.tn("index.pending", restants).arg(Commons.I18n.formatNumber(restants, 0))
  }

  // « 2,1 Mo » ou « 2.1 MB » : unités et séparateur décimal de la langue.
  function tailleLisible(octets) {
    var t = Recherche.taille(octets)
    return Commons.I18n.formatNumber(t.valeur, t.decimales) + " " + strings.t("size.units").split(",")[t.rang]
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  ListModel { id: displayModel }

  Process {
    id: lecture
    command: ["bash", root.script, "--list"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.charger(text)
    }
  }

  Process {
    id: lectureUsage
    command: ["bash", root.script, "--usage"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.chargerUsage(text)
    }
  }

  Process {
    id: contenu
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.contenuRecu(text)
    }
    onRunningChanged: if (!running && root.contenuEnAttente) root.lancerContenu()
  }

  Timer {
    id: delaiContenu
    interval: 150
    onTriggered: root.lancerContenu()
  }

  Process {
    id: lectureTelechargements
    command: ["xdg-user-dir", "DOWNLOAD"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.dossierTelechargements = Recherche.telechargements(text, root.maison)
    }
  }

  Process {
    id: miniature
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.apercuRecu(text)
    }
    onRunningChanged: if (!running && root.apercuEnAttente) root.lancerApercu()
  }

  Process {
    id: lectureTexte
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.texteRecu(text)
    }
    onRunningChanged: if (!running && root.texteEnAttente && root.selectionEnTexte) root.lancerTexte()
  }

  Timer {
    id: delaiApercu
    interval: 70
    onTriggered: root.lancerApercu()
  }

  component Texte: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    elide: Text.ElideMiddle
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "open-file"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          // Menu ouvert : il garde toutes les touches pour lui.
          // Confirmation en attente : Entrée lance l'action, Échap revient au menu.
          if (root.confirmationPour !== "") {
            if (event.key === Qt.Key_Escape) root.confirmationPour = ""
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.executerAction(root.confirmationPour, true)
            event.accepted = true
            return
          }
          if (root.menuOuvert) {
            var n = root.actionsSelection.length
            if (event.key === Qt.Key_Escape) root.menuOuvert = false
            else if (event.key === Qt.Key_Up) root.menuIndex = (root.menuIndex - 1 + n) % n
            else if (event.key === Qt.Key_Down) root.menuIndex = (root.menuIndex + 1) % n
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.executerAction(root.actionsSelection[root.menuIndex])
            event.accepted = true
            return
          }
          if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.AltModifier)) {
            root.ouvrirMenu()
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
            root.executerAction("copier")
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.dismiss()
            event.accepted = true
          } else if (event.key === Qt.Key_Tab) {
            root.basculerLecture()
            event.accepted = true
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            root.select(-1)
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            root.select(1)
            event.accepted = true
          } else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            var page = Math.max(2, Math.floor(resultList.height / root.rowHeight))
            root.select(event.key === Qt.Key_PageUp ? -page : page)
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) root.revealIndex(root.selectedIndex)
            else root.activateIndex(root.selectedIndex)
            event.accepted = true
          } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
            root.setFilter(root.filterText + event.text)
            event.accepted = true
          }
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        // Recherche à gauche, nombre de fichiers à droite.
        Item {
          width: parent.width
          height: root.headerHeight

          Texte {
            anchors.left: parent.left
            anchors.right: compte.left
            anchors.rightMargin: root.contentSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: root.filterText || strings.t("search.placeholder")
            opacity: root.filterText ? 1 : 0.58
            font.pixelSize: Style.font.heading
            elide: Text.ElideRight
          }

          Texte {
            id: compte
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.listeLue
              ? root.decompte(root.lignes.length, root.total) + root.indexation(root.restants)
              : strings.t("list.loading")
            opacity: 0.58
          }
        }

        Row {
          width: parent.width
          height: parent.height - root.headerHeight - root.contentSpacing
          spacing: root.contentSpacing

          Item {
            id: listPane
            width: Math.round((parent.width - parent.spacing) * 0.56)
            height: parent.height

            ListView {
              id: resultList
              anchors.fill: parent
              model: displayModel
              clip: true
              boundsBehavior: Flickable.StopAtBounds

              delegate: Rectangle {
                id: row
                required property int index
                required property string nom
                required property string dossier
                required property string extrait
                required property string glyphe

                readonly property bool hasCursor: index === root.selectedIndex

                width: resultList.width
                height: root.rowHeight
                radius: root.cornerRadius
                color: hasCursor ? root.selectedBackground : "transparent"

                Text {
                  id: icon
                  textFormat: Text.PlainText
                  anchors.left: parent.left
                  anchors.leftMargin: Style.spacing.md
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.font.heading + Style.space(6)
                  text: row.glyphe
                  color: row.hasCursor ? root.selectedText : root.foreground
                  opacity: row.hasCursor ? 1 : 0.7
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.heading
                  horizontalAlignment: Text.AlignHCenter
                }

                Column {
                  anchors.left: icon.right
                  anchors.leftMargin: Style.spacing.md
                  anchors.right: parent.right
                  anchors.rightMargin: Style.spacing.md
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Texte {
                    width: parent.width
                    text: row.nom
                    color: row.hasCursor ? root.selectedText : root.foreground
                    font.pixelSize: Style.font.title
                  }

                  // Un fichier trouvé par son contenu montre le passage, pas son dossier
                  // (qui reste affiché dans le volet d'aperçu).
                  Texte {
                    width: parent.width
                    text: row.extrait !== "" ? row.extrait : row.dossier
                    color: row.hasCursor ? root.selectedText : root.foreground
                    opacity: 0.62
                    font.italic: row.extrait !== ""
                    elide: row.extrait !== "" ? Text.ElideRight : Text.ElideMiddle
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  // Un vrai déplacement du pointeur seulement : ni la liste qui défile
                  // dessous, ni une ligne qui apparaît sous un pointeur immobile (les
                  // résultats trouvés par le contenu arrivent après coup).
                  onPositionChanged: function(mouse) {
                    var p = mapToItem(listPane, mouse.x, mouse.y)
                    var immobile = p.x === root.pointeurX && p.y === root.pointeurY
                    var connu = root.pointeurX >= 0
                    root.pointeurX = p.x
                    root.pointeurY = p.y
                    if (connu && !immobile) root.selectedIndex = row.index
                  }
                  onClicked: root.activateIndex(row.index)
                }
              }
            }

            Texte {
              anchors.centerIn: parent
              width: parent.width - 2 * root.contentMargin
              visible: root.listeLue && displayModel.count === 0 && !root.contenuEnCours
              text: strings.t("list.noMatch").arg(root.filterText)
              opacity: 0.7
              font.pixelSize: Style.font.title
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }
          }

          // Aperçu du fichier sélectionné : miniature ou icône, puis nom, taille, date, dossier.
          Item {
            id: previewPane
            width: parent.width - listPane.width - parent.spacing
            height: parent.height
            visible: root.selection !== null

            // Menu d'actions, par-dessus l'aperçu.
            Rectangle {
              id: menuActions
              anchors.fill: parent
              z: 10
              visible: root.menuOuvert
              radius: root.cornerRadius
              color: root.background

              MouseArea {
                anchors.fill: parent
                onClicked: {
                  root.confirmationPour = ""
                  root.menuOuvert = false
                }
              }

              Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(4)

                Texte {
                  width: parent.width
                  bottomPadding: root.contentSpacing
                  text: root.selection ? root.selection.nom : ""
                  font.pixelSize: Style.font.title
                  horizontalAlignment: Text.AlignHCenter
                }

                // Confirmation : à la place des actions, l'avertissement et les touches.
                Texte {
                  width: parent.width
                  visible: root.confirmationPour !== ""
                  text: strings.t("confirm.title")
                  font.pixelSize: Style.font.title
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideNone
                  wrapMode: Text.WordWrap
                }

                Texte {
                  width: parent.width
                  visible: root.confirmationPour !== ""
                  text: strings.t("confirm.body")
                  opacity: 0.8
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideNone
                  wrapMode: Text.WordWrap
                }

                Texte {
                  width: parent.width
                  visible: root.confirmationPour !== ""
                  topPadding: root.contentSpacing
                  text: strings.t("confirm.keys")
                  opacity: 0.62
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideNone
                  wrapMode: Text.WordWrap
                }

                Repeater {
                  model: root.confirmationPour === "" ? root.actionsSelection : []

                  delegate: Rectangle {
                    id: ligneAction
                    required property int index
                    required property string modelData
                    readonly property bool active: index === root.menuIndex

                    width: parent.width
                    height: Style.font.title + Style.spacing.controlPaddingY * 2
                    radius: root.cornerRadius
                    color: active ? root.selectedBackground : "transparent"

                    Texte {
                      anchors.fill: parent
                      anchors.leftMargin: Style.spacing.md
                      anchors.rightMargin: Style.spacing.md
                      verticalAlignment: Text.AlignVCenter
                      text: strings.t("action." + ligneAction.modelData)
                      color: ligneAction.active ? root.selectedText : root.foreground
                      font.pixelSize: Style.font.title
                      elide: Text.ElideRight
                    }

                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onPositionChanged: root.menuIndex = ligneAction.index
                      onClicked: root.executerAction(ligneAction.modelData)
                    }
                  }
                }
              }
            }

            Column {
              id: details
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              spacing: Style.space(4)

              Texte {
                width: parent.width
                text: root.selection ? root.selection.nom : ""
                font.pixelSize: Style.font.title
                horizontalAlignment: Text.AlignHCenter
              }

              Texte {
                width: parent.width
                text: root.selection
                  ? root.tailleLisible(root.selection.taille) + "  ·  " + root.dateLisible(root.selection.date)
                  : ""
                opacity: 0.62
                horizontalAlignment: Text.AlignHCenter
              }

              Texte {
                width: parent.width
                text: root.selection ? root.selection.dossier : ""
                opacity: 0.62
                horizontalAlignment: Text.AlignHCenter
              }

              // Raccourcis : sur une ligne si elle tient dans le volet, sinon un par ligne.
              // Rien n'est coupé, quelles que soient la résolution et la langue.
              Texte {
                id: raccourcis
                readonly property var liste: Recherche.seLit(root.genreSelection)
                  ? [strings.t("hint.open"), strings.t("hint.reveal"), strings.t("hint.actions"), strings.t("hint.play")]
                  : [strings.t("hint.open"), strings.t("hint.reveal"), strings.t("hint.actions")]

                width: parent.width
                topPadding: Style.space(6)
                text: mesureRaccourcis.implicitWidth <= width ? mesureRaccourcis.text : liste.join("\n")
                opacity: 0.62
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideNone
                wrapMode: Text.WordWrap
              }

              Texte {
                id: mesureRaccourcis
                visible: false
                height: 0
                text: raccourcis.liste.join("  ·  ")
              }
            }

            Item {
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: details.top
              anchors.bottomMargin: root.contentSpacing

              Image {
                id: thumbnail
                anchors.fill: parent
                source: root.apercuSource
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
                visible: status === Image.Ready && !root.videoEnLecture
              }

              // Début d'un fichier Markdown, mis en forme ; ce qui dépasse du volet est coupé.
              // Les liens ne sont pas actifs : Entrée ouvre le fichier.
              Item {
                anchors.fill: parent
                clip: true
                visible: root.texteApercu !== ""

                Text {
                  width: parent.width
                  text: root.texteApercu
                  textFormat: Text.MarkdownText
                  wrapMode: Text.Wrap
                  color: root.foreground
                  linkColor: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
              }

              Loader {
                id: lecteur
                anchors.fill: parent
                active: root.lecturePour !== ""
                source: root.lectureGenre === "audio" ? "AudioPreview.qml" : "VideoPreview.qml"
                onLoaded: item.source = root.adresse(root.lecturePour)
              }

              Text {
                anchors.centerIn: parent
                id: bigIcon
                textFormat: Text.PlainText
                visible: !thumbnail.visible && !root.videoEnLecture && root.texteApercu === ""
                text: Recherche.icone(root.genreSelection)
                color: root.foreground
                opacity: root.audioEnLecture ? 0.9 : 0.35
                font.family: root.fontFamily
                font.pixelSize: Style.font.displayLarge * 2
              }

              // Pré-écoute en cours : position et durée du morceau.
              Texte {
                anchors.top: bigIcon.bottom
                anchors.topMargin: root.contentSpacing
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.audioEnLecture
                text: root.audioEnLecture
                  ? Recherche.dureeLisible(lecteur.item.position) + " / " + Recherche.dureeLisible(lecteur.item.duree)
                  : ""
                opacity: 0.7
              }
            }
          }
        }
      }
    }
  }
}
