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
  // Rang où s'insèrent les fichiers trouvés par leur contenu (voir Recherche.fusionner).
  property int placeContenu: 0
  // Scores d'usage (fichiers déjà ouverts d'ici) et entrées rangées par clé, pour l'index.
  property var scores: ({})
  property var parCle: ({})
  // Filtre par type ou par date (voir FILTRES dans Search.js), et ce qu'il garde de la liste.
  property string filtre: "tout"
  property var entreesVues: []
  readonly property var scoresVus: filtre === "recents" ? ({}) : scores
  // Aperçu en grand (Ctrl+P) : le fichier, sa page, et l'image quand elle est prête.
  property bool grandOuvert: false
  property string grandChemin: ""
  property int grandPage: 1
  property int grandPages: 1
  property string grandSource: ""
  property bool grandEnAttente: false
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
  // Vrai quand ce texte est celui d'un document bureautique : il s'affiche tel quel.
  property bool texteSimple: false
  // Durée et étiquettes du morceau sélectionné (voir Recherche.etiquettes) : nul tant
  // qu'elles ne sont pas lues.
  property var infosAudio: null
  property string infosPour: ""
  property bool infosEnAttente: false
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

  // Formulaire ouvert sur un fichier : « nommer », « deplacer », sinon vide. Le fichier visé
  // est retenu à l'ouverture : c'est lui qui sera touché, quoi que devienne la sélection.
  property string formulaire: ""
  property string formulaireChemin: ""
  property string formulaireExtension: ""
  property string formulaireErreur: ""
  property var dossiers: []
  property var dossiersTrouves: []
  property int dossierIndex: 0
  // Opération en cours, puis celles qu'on peut annuler, la plus récente à la fin :
  // { genre, actuel, origine }, en chemins absolus.
  property var operationEnCours: null
  property var annulations: []
  // Après une opération, le fichier à resélectionner dans la liste relue (« ~/… »).
  property string aSelectionner: ""
  property string message: ""
  property bool messageErreur: false

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color scrim: Commons.Color.menu.scrim
  // La ligne choisie : un verre teinté d'accent, cerné d'un trait fin. Le texte garde sa
  // couleur, lisible sur cette teinte légère quel que soit le thème.
  readonly property color selectedBackground: Util.alpha(accent, 0.14)
  readonly property color selectedBorder: Util.alpha(accent, 0.45)
  readonly property color selectedText: foreground
  // Coins adoucis même si le bureau est à angles droits ; plus ronds si le bureau l'est plus.
  readonly property int cornerRadius: Math.max(Style.cornerRadius, Style.space(8))
  readonly property int cardRadius: cornerRadius + Style.space(6)
  // Le fond laisse deviner le bureau. Hyprland le floute si une règle le demande pour
  // « open-file » (voir README) ; il reste lisible sans flou. Le voile de l'écran passe
  // dessous : la carte est allégée d'autant, pour une opacité de 0,84 au total.
  readonly property color verre: Util.alpha(background,
    Math.min(background.a, Math.max(0.4, 1 - 0.16 / Math.max(0.01, 1 - scrim.a))))
  // Traits de séparation et fonds discrets, tirés de la couleur du texte : ils suivent le
  // thème, clair ou sombre.
  readonly property color trait: Util.alpha(foreground, 0.12)
  readonly property color voile: Util.alpha(foreground, 0.05)
  readonly property color capuchon: Util.alpha(foreground, 0.10)
  readonly property color accent: Commons.Color.accent
  readonly property int footerHeight: Style.font.body + Style.spacing.controlPaddingY * 2 + Style.space(4)
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int contentSpacing: Style.spacing.md
  property int headerHeight: Style.font.heading + Style.spacing.controlPaddingY * 2 + Style.space(14)
  property int rowHeight: Style.font.title + Style.font.body + Style.spacing.controlPaddingY * 2 + Style.space(10)
  property int cardWidth: Math.min(Style.space(1040), panel.width - Style.gapsOut * 2)
  property int cardHeight: Math.min(Style.space(664), panel.height - Style.gapsOut * 2)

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
    root.filtre = "tout"
    root.appliquerFiltre()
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
    root.appliquerFiltre()
    root.listeLue = true
    if (root.opened) {
      root.rebuildDisplay()
      root.reselectionner(0)
    }
    // L'index du contenu se met à jour derrière, sans retenir le panneau ; il peut finir
    // après sa fermeture.
    Quickshell.execDetached(["bash", root.scriptIndex, "--update"])
  }

  function appliquerFiltre() {
    root.entreesVues = Recherche.parFiltre(root.entrees, root.filtre, Date.now() / 1000)
    root.parCle = Recherche.indexer(root.entreesVues)
  }

  function choisirFiltre(id) {
    if (id === root.filtre) return
    root.filtre = id
    root.appliquerFiltre()
    root.aSelectionner = ""
    root.selectedIndex = 0
    root.rebuildDisplay()
  }

  // Aperçu en grand du fichier sélectionné : un PDF, page par page, ou une image.
  function agrandir() {
    if (!root.cheminSelection) return
    if (root.genreSelection !== "pdf" && root.genreSelection !== "image") {
      root.annoncer(strings.t("large.none"), true)
      return
    }
    root.menuOuvert = false
    root.grandChemin = root.cheminSelection
    root.grandPages = 1
    root.grandPage = 1
    root.grandSource = root.apercuSource
    root.grandOuvert = true
    root.lancerGrand()
  }

  function tournerPage(page) {
    var voulue = Math.max(1, Math.min(root.grandPages, page))
    if (voulue === root.grandPage) return
    root.grandPage = voulue
    root.lancerGrand()
  }

  function lancerGrand() {
    root.grandEnAttente = lectureGrand.running
    if (lectureGrand.running) return
    lectureGrand.command = ["bash", root.script, "--large", root.grandChemin, String(root.grandPage)]
    lectureGrand.running = true
  }

  // Une réponse dépassée (autre page ou autre fichier demandé depuis) n'est pas montrée.
  function grandRecu(texte) {
    if (!root.grandOuvert || root.grandEnAttente) return
    var lignes = texte.split("\n")
    root.grandPages = Math.max(1, parseInt(lignes[0], 10) || 1)
    if (lignes[1]) root.grandSource = root.adresse(lignes[1])
  }

  function chargerUsage(texte) {
    root.scores = Recherche.usage(texte, Math.floor(Date.now() / 1000), root.maison)
    if (root.opened && root.listeLue) root.rebuildDisplay()
  }

  // Ce que la liste montre d'un fichier : son nom avec les lettres trouvées en gras, son
  // dossier ou le passage trouvé, sa date, et le groupe sous lequel il est rangé.
  function ligne(e) {
    return {
      nom: e.nom,
      riche: Recherche.surligner(e.nom, root.filterText),
      dossier: e.dossier,
      extrait: e.extrait || "",
      quand: root.dateCourte(e.date),
      groupe: Recherche.groupe(e, root.filterText, root.scoresVus),
      glyphe: Recherche.icone(Recherche.genre(e.nom))
    }
  }

  function rebuildDisplay() {
    var resultat = Recherche.filtrer(root.entreesVues, root.filterText, root.limite, root.scoresVus)
    root.lignes = resultat.lignes
    root.total = resultat.total
    root.placeContenu = resultat.place === undefined ? resultat.lignes.length : resultat.place

    displayModel.clear()
    for (var i = 0; i < resultat.lignes.length; i++) {
      var e = resultat.lignes[i]
      displayModel.append(root.ligne(e))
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
    root.contenuPour = root.filtre + "\n" + root.filterText
    var critere = Recherche.critere(root.filtre, Date.now() / 1000)
    contenu.command = ["bash", root.scriptIndex, "--search-in", critere.extensions, critere.depuis].concat(mots)
    contenu.running = true
  }

  // Les fichiers trouvés par leur contenu s'insèrent après ceux trouvés par leur nom. Le
  // fichier choisi le reste, sauf si l'on n'a pas encore bougé de la première ligne : c'est
  // alors la meilleure réponse qui est proposée. Une réponse arrivée après un changement de
  // recherche n'est pas affichée.
  function contenuRecu(texte) {
    if (!root.opened || root.contenuPour !== root.filtre + "\n" + root.filterText) return
    var resultat = Recherche.fusionner(root.lignes, texte, root.parCle, root.limite, root.placeContenu)
    root.restants = resultat.restants
    if (resultat.inseres === 0) return
    var choisi = root.selectedIndex > 0 && root.selection ? Recherche.cle(root.selection) : ""
    if (displayModel.count > resultat.place) displayModel.remove(resultat.place, displayModel.count - resultat.place)
    for (var i = resultat.place; i < resultat.lignes.length; i++) displayModel.append(root.ligne(resultat.lignes[i]))
    root.lignes = resultat.lignes
    root.total += resultat.ajoutes
    if (choisi !== "") {
      for (i = 0; i < root.lignes.length; i++) if (Recherche.cle(root.lignes[i]) === choisi) break
      root.selectedIndex = i < root.lignes.length ? i : 0
    }
    root.reselectionner(0)
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  // Remet la sélection sur le fichier qui vient d'être touché, à partir de la ligne « debut ».
  function reselectionner(debut) {
    if (root.aSelectionner === "") return
    for (var i = debut; i < root.lignes.length; i++) {
      if (Recherche.cle(root.lignes[i]) !== root.aSelectionner) continue
      root.aSelectionner = ""
      root.selectedIndex = i
      resultList.positionViewAtIndex(i, ListView.Contain)
      return
    }
  }

  // Chemin absolu → « ~/… », comme dans la liste.
  function abreger(chemin) {
    return chemin.indexOf(root.maison + "/") === 0 ? "~" + chemin.slice(root.maison.length) : chemin
  }

  function nomDe(chemin) {
    return chemin.slice(chemin.lastIndexOf("/") + 1)
  }

  function annoncer(texte, erreur) {
    root.message = texte
    root.messageErreur = erreur === true
    finMessage.restart()
  }

  // Le formulaire de renommage ou de déplacement, à la place du menu d'actions.
  function ouvrirFormulaire(genre) {
    if (!root.cheminSelection || root.occupe) return
    root.menuOuvert = false
    root.formulaireChemin = root.cheminSelection
    root.formulaireErreur = ""
    if (genre === "nommer") {
      var nom = Recherche.decouperNom(root.selection.nom)
      root.formulaireExtension = nom.extension
      champFormulaire.text = nom.base
    } else {
      root.formulaireExtension = ""
      champFormulaire.text = ""
      lectureDossiers.running = true
    }
    root.formulaire = genre
    root.proposerDossiers()
    champFormulaire.selectAll()
    champFormulaire.forceActiveFocus()
  }

  function fermerFormulaire() {
    if (root.formulaire === "") return
    root.formulaire = ""
    keyCatcher.forceActiveFocus()
  }

  function proposerDossiers() {
    root.dossierIndex = 0
    if (root.formulaire !== "deplacer") return
    var chemin = root.abreger(root.formulaireChemin)
    root.dossiersTrouves = Recherche.filtrerDossiers(root.dossiers, champFormulaire.text, 7, root.entrees,
      chemin.slice(0, chemin.lastIndexOf("/")))
  }

  function validerFormulaire() {
    var chemin = root.formulaireChemin
    if (root.formulaire === "nommer") {
      var nom = Recherche.nomCompose(champFormulaire.text, root.formulaireExtension)
      if (nom === root.nomDe(chemin)) root.fermerFormulaire()
      else if (nom === "") root.formulaireErreur = strings.t("erreur.nom")
      else root.operer("nommer", ["--rename", chemin, nom], chemin)
    } else if (root.dossiersTrouves.length > 0) {
      var dossier = root.dossiersTrouves[root.dossierIndex]
      root.operer("deplacer", ["--move", chemin, root.maison + dossier.slice(1)], chemin)
    }
  }

  // Une opération à la fois, et jamais sur une liste en train d'être relue : la ligne choisie
  // pourrait ne plus être celle que l'on croit.
  readonly property bool occupe: operation.running || lecture.running

  function operer(genre, arguments_, origine) {
    if (root.occupe) return
    root.operationEnCours = { genre: genre, origine: origine }
    operation.command = ["bash", root.script].concat(arguments_)
    operation.running = true
  }

  function jeterSelection() {
    if (root.cheminSelection) root.operer("corbeille", ["--trash", root.cheminSelection], root.cheminSelection)
  }

  function annuler() {
    if (root.occupe) return
    if (root.annulations.length === 0) {
      root.annoncer(strings.t("erreur.rien"), true)
      return
    }
    var a = root.annulations[root.annulations.length - 1]
    root.operer("annuler", [a.genre === "corbeille" ? "--untrash" : "--putback", a.actuel, a.origine], a.origine)
  }

  function operationRecue(texte) {
    var o = root.operationEnCours
    root.operationEnCours = null
    if (!o) return
    var resultat = Recherche.resultatOperation(texte)
    if (!resultat.ok) {
      // Une annulation devenue impossible cède la place à la précédente ; un nom repris entre
      // temps, lui, peut se libérer.
      if (o.genre === "annuler" && resultat.code === "absent") root.annulations = root.annulations.slice(0, -1)
      var erreur = strings.t("erreur." + resultat.code)
      if (root.formulaire !== "") root.formulaireErreur = erreur
      else root.annoncer(erreur, true)
      return
    }
    if (o.genre === "annuler") root.annulations = root.annulations.slice(0, -1)
    else if (resultat.chemin !== "")
      root.annulations = root.annulations.concat([{ genre: o.genre, actuel: resultat.chemin, origine: o.origine }]).slice(-20)

    var nom = root.nomDe(o.genre === "nommer" ? resultat.chemin : o.origine)
    if (o.genre === "deplacer") {
      var arrivee = root.abreger(resultat.chemin)
      nom = arrivee.slice(0, arrivee.lastIndexOf("/"))
    }
    root.annoncer(strings.t("fait." + o.genre).arg(nom), false)
    root.fermerFormulaire()
    root.lecturePour = ""
    root.aSelectionner = o.genre === "corbeille" ? "" : root.abreger(resultat.chemin)
    if (root.opened) {
      lecture.running = true
      lectureUsage.running = true
    }
  }

  function setFilter(nextFilter) {
    root.aSelectionner = ""
    root.filterText = nextFilter
    root.selectedIndex = 0
    root.rebuildDisplay()
  }

  function select(delta) {
    if (displayModel.count === 0) return
    root.aSelectionner = ""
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
    if (id === "nommer" || id === "deplacer") {
      root.ouvrirFormulaire(id)
      return
    }
    if (id === "corbeille") {
      root.menuOuvert = false
      root.jeterSelection()
      return
    }
    if (Recherche.actionIA(id) && !confirme && Recherche.aConfirmer(root.selection.dossier, root.dossierTelechargements)) {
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
    root.fermerFormulaire()
    root.grandOuvert = false
    root.message = ""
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
    root.infosAudio = null
    root.lecturePour = ""
    delaiApercu.stop()
    if (!root.opened || !root.cheminSelection) return
    if (Recherche.aMiniature(root.genreSelection) || root.selectionEnTexte || root.genreSelection === "audio")
      delaiApercu.restart()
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
    if (!root.opened || root.textePour !== root.cheminSelection) return
    root.texteSimple = Recherche.texteSimple(root.selection.nom)
    root.texteApercu = root.texteSimple
      ? Recherche.apercuSimple(texte, root.lignesApercu)
      : Recherche.apercuMarkdown(texte, root.lignesApercu)
  }

  // Lit la durée et les étiquettes du morceau sélectionné. Le fichier est seulement décrit,
  // par ffprobe dans le bac à sable : rien n'est joué avant Tab.
  function lancerInfos() {
    if (lectureInfos.running) {
      root.infosEnAttente = true
      return
    }
    root.infosEnAttente = false
    root.infosPour = root.cheminSelection
    lectureInfos.command = ["bash", root.script, "--tags", root.infosPour]
    lectureInfos.running = true
  }

  function infosRecues(texte) {
    if (root.opened && root.infosPour === root.cheminSelection)
      root.infosAudio = Recherche.etiquettes(texte)
  }

  function lancerApercu() {
    if (!root.opened || !root.cheminSelection) return
    if (root.selectionEnTexte) {
      root.lancerTexte()
      return
    }
    if (root.genreSelection === "audio") {
      root.lancerInfos()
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

  // Couleur de l'icône d'un genre, prise dans la palette du thème.
  function teinte(nomGenre) {
    if (nomGenre === "pdf") return Commons.Color.urgent
    if (nomGenre === "image") return Commons.Color.magenta
    if (nomGenre === "video") return Commons.Color.warning
    if (nomGenre === "audio") return Commons.Color.cyan
    return root.accent
  }

  function dateLisible(secondes) {
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(secondes * 1000), "d MMM yyyy, HH:mm")
  }

  // Date d'une ligne de la liste, au plus court : l'heure aujourd'hui, le jour cette année,
  // sinon le mois et l'année.
  function dateCourte(secondes) {
    var date = new Date(secondes * 1000), maintenant = new Date()
    var locale = Qt.locale(Commons.I18n.formatLocale)
    if (date.toDateString() === maintenant.toDateString()) return locale.toString(date, "HH:mm")
    return locale.toString(date, date.getFullYear() === maintenant.getFullYear() ? "d MMM" : "MMM yyyy")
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
    return strings.tn("index.pending", restants).arg(Commons.I18n.formatNumber(restants, 0))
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

  Process {
    id: lectureInfos
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.infosRecues(text)
    }
    onRunningChanged: if (!running && root.infosEnAttente && root.genreSelection === "audio") root.lancerInfos()
  }

  Process {
    id: lectureGrand
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.grandRecu(text)
    }
    onRunningChanged: if (!running && root.grandEnAttente) root.lancerGrand()
  }

  Process {
    id: operation
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.operationRecue(text)
    }
  }

  Process {
    id: lectureDossiers
    command: ["bash", root.script, "--dirs"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.dossiers = Recherche.lireDossiers(text)
        root.proposerDossiers()
      }
    }
  }

  Timer {
    id: finMessage
    interval: 8000
    onTriggered: root.message = ""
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

  // Intertitre : petites capitales espacées, en retrait.
  component Intertitre: Texte {
    opacity: 0.55
    font.pixelSize: Style.font.caption
    font.capitalization: Font.AllUppercase
    font.letterSpacing: Style.space(1)
    elide: Text.ElideRight
  }

  // Une touche dessinée comme une touche, et ce qu'elle fait.
  component Touche: Row {
    id: touche
    property string touches
    property string effet
    spacing: Style.spacing.sm
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: Math.max(capuchonTexte.implicitWidth + Style.space(10), height)
      height: capuchonTexte.implicitHeight + Style.space(4)
      radius: Math.min(Style.space(4), root.cornerRadius)
      color: root.voile
      border.width: 1
      border.color: root.trait
      Texte {
        id: capuchonTexte
        anchors.centerIn: parent
        text: touche.touches
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideNone
      }
    }
    Texte {
      anchors.verticalCenter: parent.verticalCenter
      text: touche.effet
      opacity: 0.62
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideNone
    }
  }

  // Une ligne « Dossier   ~/Documents » du volet d'aperçu.
  component Detail: Item {
    id: detail
    property string titre
    property string valeur
    width: parent ? parent.width : 0
    height: valeurTexte.implicitHeight
    Texte {
      id: titreTexte
      width: Style.space(84)
      text: detail.titre
      opacity: 0.55
      elide: Text.ElideRight
    }
    Texte {
      id: valeurTexte
      anchors.left: titreTexte.right
      anchors.right: parent.right
      text: detail.valeur
    }
  }

  // Le curseur du champ de recherche ne clignote que panneau ouvert.
  Timer {
    id: clignotement
    property bool allume: true
    interval: 530
    repeat: true
    running: root.opened
    onRunningChanged: allume = true
    onTriggered: allume = !allume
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
      radius: root.cardRadius
      anchors.centerIn: parent
      color: root.verre
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          // Aperçu en grand : les flèches tournent les pages, Entrée ouvre le fichier.
          if (root.grandOuvert) {
            var ctrlP = event.key === Qt.Key_P && event.modifiers === Qt.ControlModifier
            if (event.key === Qt.Key_Escape || ctrlP) root.grandOuvert = false
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) root.tournerPage(root.grandPage + 1)
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) root.tournerPage(root.grandPage - 1)
            else if (event.key === Qt.Key_Home) root.tournerPage(1)
            else if (event.key === Qt.Key_End) root.tournerPage(root.grandPages)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.activateIndex(root.selectedIndex)
            event.accepted = true
            return
          }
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
          if (event.key === Qt.Key_P && event.modifiers === Qt.ControlModifier) {
            root.agrandir()
            event.accepted = true
            return
          }
          // La recherche s'écrit toujours à la fin : les flèches de côté sont libres.
          if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            root.choisirFiltre(Recherche.filtreVoisin(root.filtre, event.key === Qt.Key_Right ? 1 : -1))
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_F2) {
            root.ouvrirFormulaire("nommer")
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_D && event.modifiers === Qt.ControlModifier) {
            root.ouvrirFormulaire("deplacer")
            event.accepted = true
            return
          }
          // Touche gardée enfoncée : un seul fichier part à la corbeille, une seule annulation.
          if (event.key === Qt.Key_Delete && !(event.modifiers & ~Qt.KeypadModifier)) {
            if (!event.isAutoRepeat) root.jeterSelection()
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Z && event.modifiers === Qt.ControlModifier) {
            if (!event.isAutoRepeat) root.annuler()
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else if (root.filtre !== "tout") root.choisirFiltre("tout")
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

      Item {
        id: contenuCarte
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset

        // Le champ de recherche : une loupe, le texte et son curseur, puis le décompte.
        Rectangle {
          id: champ
          width: parent.width
          height: root.headerHeight
          radius: root.cornerRadius
          color: root.voile
          border.width: 1
          border.color: root.filterText ? root.selectedBorder : root.trait

          Text {
            id: loupe
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.leftMargin: Style.spacing.xxl
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(0xF0349)
            color: root.foreground
            opacity: 0.6
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading + Style.space(2)
          }

          Texte {
            id: saisie
            anchors.left: loupe.right
            anchors.leftMargin: Style.spacing.xl
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, compte.x - x - Style.spacing.xxl)
            text: root.filterText
            font.pixelSize: Style.font.heading
            // Un texte trop long garde sa fin sous les yeux : c'est là qu'on tape.
            elide: Text.ElideLeft
          }

          Rectangle {
            anchors.left: saisie.right
            anchors.leftMargin: root.filterText ? Style.space(2) : 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1, Style.space(2))
            height: Style.font.heading + Style.space(4)
            color: root.accent
            visible: clignotement.allume
          }

          Texte {
            anchors.left: saisie.right
            anchors.leftMargin: Style.space(8)
            anchors.right: compte.left
            anchors.rightMargin: Style.spacing.xxl
            anchors.verticalCenter: parent.verticalCenter
            visible: root.filterText === ""
            text: strings.t("search.placeholder")
            opacity: 0.45
            font.pixelSize: Style.font.heading
            elide: Text.ElideRight
          }

          Row {
            id: compte
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.xxl
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.lg

            // Un point d'accent tant que la recherche dans le contenu n'a pas répondu.
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              radius: width / 2
              color: root.accent
              visible: root.contenuEnCours
            }
            Texte {
              anchors.verticalCenter: parent.verticalCenter
              visible: root.restants > 0
              text: root.indexation(root.restants)
              opacity: 0.5
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideNone
            }
            Texte {
              anchors.verticalCenter: parent.verticalCenter
              text: root.listeLue ? root.decompte(root.lignes.length, root.total) : strings.t("list.loading")
              opacity: 0.6
              elide: Text.ElideNone
            }
          }
        }

        // Les filtres, puis le rappel des touches.
        Item {
          id: filtres
          anchors.top: champ.bottom
          anchors.topMargin: Style.spacing.lg
          width: parent.width
          height: Style.font.body + Style.space(14)

          Row {
            id: rangeeFiltres
            height: parent.height
            spacing: Style.spacing.md

            Repeater {
              model: Recherche.FILTRES
              delegate: Rectangle {
                id: puce
                required property string modelData
                readonly property bool active: modelData === root.filtre
                width: puceTexte.implicitWidth + Style.space(22)
                height: parent.height
                radius: height / 2
                color: active ? Util.alpha(root.accent, 0.18) : puceSouris.containsMouse ? root.capuchon : root.voile
                border.width: 1
                border.color: active ? root.selectedBorder : root.trait
                Texte {
                  id: puceTexte
                  anchors.centerIn: parent
                  text: strings.t("filter." + puce.modelData)
                  opacity: puce.active ? 1 : 0.7
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideNone
                }
                MouseArea {
                  id: puceSouris
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.fermerFormulaire()
                    root.choisirFiltre(puce.modelData)
                  }
                }
              }
            }
            Touche { height: parent.height; touches: "← →"; effet: strings.t("key.filter") }
          }
          Touche {
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.md
            height: parent.height
            visible: root.genreSelection === "pdf" || root.genreSelection === "image"
            touches: "Ctrl P"
            effet: strings.t("key.zoom")
          }
        }

        // Liste à gauche, aperçu à droite, un trait entre les deux.
        Item {
          id: corps
          anchors.top: filtres.bottom
          anchors.topMargin: Style.spacing.lg
          anchors.bottom: pied.top
          anchors.bottomMargin: Style.spacing.xxl
          width: parent.width

          Item {
            id: listPane
            width: Math.round(parent.width * 0.54)
            height: parent.height

            ListView {
              id: resultList
              anchors.fill: parent
              anchors.rightMargin: Style.spacing.xxl
              model: displayModel
              clip: true
              boundsBehavior: Flickable.StopAtBounds

              section.property: "groupe"
              section.delegate: Item {
                required property string section
                width: resultList.width
                height: Style.font.caption + Style.space(18)
                Intertitre {
                  anchors.left: parent.left
                  anchors.leftMargin: Style.spacing.md
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: Style.space(6)
                  text: strings.t("group." + parent.section)
                }
              }

              delegate: Rectangle {
                id: row
                required property int index
                required property string nom
                required property string riche
                required property string dossier
                required property string extrait
                required property string quand
                required property string glyphe

                readonly property bool hasCursor: index === root.selectedIndex
                readonly property color encre: hasCursor ? root.selectedText : root.foreground

                width: resultList.width
                height: root.rowHeight
                radius: root.cornerRadius
                color: hasCursor ? root.selectedBackground : "transparent"
                border.width: hasCursor ? 1 : 0
                border.color: root.selectedBorder
                readonly property color teinte: root.teinte(Recherche.genre(nom))

                // L'icône du genre, sur une pastille.
                Rectangle {
                  id: icon
                  anchors.left: parent.left
                  anchors.leftMargin: Style.spacing.md
                  anchors.verticalCenter: parent.verticalCenter
                  width: root.rowHeight - Style.space(14)
                  height: width
                  radius: Math.min(Style.space(6), root.cornerRadius)
                  color: Util.alpha(row.teinte, row.hasCursor ? 0.22 : 0.12)
                  Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: row.glyphe
                    color: row.teinte
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.heading
                  }
                }

                Texte {
                  id: date
                  anchors.right: parent.right
                  anchors.rightMargin: Style.spacing.xl
                  anchors.verticalCenter: parent.verticalCenter
                  text: row.quand
                  color: row.encre
                  opacity: 0.5
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideNone
                }

                Column {
                  anchors.left: icon.right
                  anchors.leftMargin: Style.spacing.xl
                  anchors.right: date.left
                  anchors.rightMargin: Style.spacing.xl
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(3)

                  // Le nom, lettres trouvées en gras. Search.js l'a échappé : aucune balise
                  // venue du nom du fichier n'y survit (voir surligner et ses tests).
                  Text {
                    width: parent.width
                    textFormat: Text.StyledText
                    text: row.riche
                    color: row.encre
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    elide: Text.ElideRight
                    maximumLineCount: 1
                  }

                  // Un fichier trouvé par son contenu montre le passage, pas son dossier
                  // (qui reste affiché dans le volet d'aperçu).
                  Texte {
                    width: parent.width
                    text: row.extrait !== "" ? "« " + row.extrait + " »" : row.dossier
                    color: row.encre
                    opacity: 0.6
                    font.pixelSize: Style.font.bodySmall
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
                    if (connu && !immobile && root.formulaire === "") root.selectedIndex = row.index
                  }
                  onClicked: {
                    if (root.formulaire !== "") root.fermerFormulaire()
                    else root.activateIndex(row.index)
                  }
                }
              }
            }

            // Rien à montrer : la loupe en grand, ce qui a été cherché, et quoi essayer.
            Column {
              // Sans fichier, pas d'aperçu : le message prend le milieu du panneau.
              x: (corps.width - width) / 2
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(corps.width - 2 * root.contentMargin, Style.space(520))
              visible: root.listeLue && displayModel.count === 0 && !root.contenuEnCours
              spacing: Style.spacing.lg

              Text {
                textFormat: Text.PlainText
                anchors.horizontalCenter: parent.horizontalCenter
                text: String.fromCodePoint(0xF0349)
                color: root.foreground
                opacity: 0.22
                font.family: root.fontFamily
                font.pixelSize: Style.font.displayLarge * 1.6
              }
              Texte {
                width: parent.width
                text: root.filterText ? strings.t("list.noMatch").arg(root.filterText) : strings.t("count.none")
                font.pixelSize: Style.font.title
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
              }
              Texte {
                width: parent.width
                visible: root.filterText !== "" || root.filtre !== "tout"
                text: root.filtre !== "tout" ? strings.t("list.filterHint").arg(strings.t("filter." + root.filtre)) : strings.t("list.noMatchHint")
                opacity: 0.55
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideNone
                wrapMode: Text.WordWrap
              }
            }
          }

          Rectangle {
            anchors.left: listPane.right
            width: 1
            height: parent.height
            color: root.trait
            visible: root.selection !== null
          }

          // Aperçu du fichier sélectionné : sa vue sur une scène, puis ce qu'on en sait.
          Item {
            id: previewPane
            anchors.left: listPane.right
            anchors.leftMargin: Style.spacing.xxl + 1
            anchors.right: parent.right
            height: parent.height
            visible: root.selection !== null

            Column {
              id: details
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.margins: Style.spacing.xl
              spacing: Style.space(5)

              Texte {
                width: parent.width
                bottomPadding: Style.space(4)
                text: root.selection ? root.selection.nom : ""
                font.pixelSize: Style.font.heading
                elide: Text.ElideNone
                wrapMode: Text.Wrap
                maximumLineCount: 2
              }
              Detail { titre: strings.t("detail.folder"); valeur: root.selection ? root.selection.dossier : "" }
              Detail { titre: strings.t("detail.size"); valeur: root.selection ? root.tailleLisible(root.selection.taille) : "" }
              Detail { titre: strings.t("detail.modified"); valeur: root.selection ? root.dateLisible(root.selection.date) : "" }
            }

            // La fiche du fichier, dans son encadré.
            Rectangle {
              id: fiche
              anchors.fill: details
              anchors.margins: -Style.spacing.xl
              z: -1
              radius: root.cornerRadius
              color: root.voile
              border.width: 1
              border.color: root.trait
            }

            Rectangle {
              id: scene
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: fiche.top
              anchors.bottomMargin: Style.spacing.xl
              radius: root.cornerRadius
              color: root.voile
              border.width: 1
              border.color: root.trait

              Image {
                id: thumbnail
                anchors.fill: parent
                anchors.margins: Style.spacing.xl
                source: root.apercuSource
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
                visible: status === Image.Ready && !root.videoEnLecture
              }

              MouseArea {
                anchors.fill: thumbnail
                visible: thumbnail.visible && (root.genreSelection === "pdf" || root.genreSelection === "image")
                cursorShape: Qt.PointingHandCursor
                onClicked: root.agrandir()
              }

              // Début d'un fichier Markdown, mis en forme ; ce qui dépasse du volet est coupé.
              // Les liens ne sont pas actifs : Entrée ouvre le fichier.
              Item {
                anchors.fill: parent
                anchors.margins: Style.spacing.huge
                clip: true
                visible: root.texteApercu !== ""

                Text {
                  width: parent.width
                  text: root.texteApercu
                  textFormat: root.texteSimple ? Text.PlainText : Text.MarkdownText
                  lineHeight: root.texteSimple ? 1.15 : 1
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
                anchors.margins: Style.spacing.xl
                active: root.lecturePour !== ""
                source: root.lectureGenre === "audio" ? "AudioPreview.qml" : "VideoPreview.qml"
                onLoaded: item.source = root.adresse(root.lecturePour)
              }

              // Pas de vue du fichier : son icône, et son extension sur une étiquette.
              Column {
                id: sansVue
                anchors.centerIn: parent
                visible: !thumbnail.visible && !root.videoEnLecture && root.texteApercu === ""
                spacing: Style.spacing.xl

                Text {
                  id: bigIcon
                  textFormat: Text.PlainText
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: Recherche.icone(root.genreSelection)
                  color: root.audioEnLecture ? root.accent : root.teinte(root.genreSelection)
                  opacity: root.audioEnLecture ? 1 : 0.6
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.displayLarge * 2
                }
                Rectangle {
                  readonly property string nomEtiquette: root.selection ? Recherche.etiquette(root.selection.nom) : ""
                  anchors.horizontalCenter: parent.horizontalCenter
                  visible: nomEtiquette !== ""
                  width: etiquetteTexte.implicitWidth + Style.space(16)
                  height: etiquetteTexte.implicitHeight + Style.space(6)
                  radius: Math.min(Style.space(4), root.cornerRadius)
                  color: root.capuchon
                  Texte {
                    id: etiquetteTexte
                    anchors.centerIn: parent
                    text: parent.nomEtiquette
                    opacity: 0.7
                    font.pixelSize: Style.font.bodySmall
                    font.letterSpacing: Style.space(1)
                    elide: Text.ElideNone
                  }
                }
                // Ce que le morceau dit de lui : titre, artiste et album, s'il les porte.
                Texte {
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: Math.min(implicitWidth, scene.width - 2 * Style.spacing.huge)
                  visible: root.infosAudio !== null && root.infosAudio.titre !== ""
                  text: root.infosAudio ? root.infosAudio.titre : ""
                  font.pixelSize: Style.font.title
                  elide: Text.ElideRight
                }
                Texte {
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: Math.min(implicitWidth, scene.width - 2 * Style.spacing.huge)
                  visible: text !== ""
                  text: root.infosAudio
                    ? [root.infosAudio.artiste, root.infosAudio.album].filter(function(v) { return v }).join("  ·  ")
                    : ""
                  opacity: 0.62
                  elide: Text.ElideRight
                }
                // La durée ; pendant la pré-écoute, la position aussi.
                Texte {
                  anchors.horizontalCenter: parent.horizontalCenter
                  visible: text !== ""
                  text: root.audioEnLecture
                    ? Recherche.dureeLisible(lecteur.item.position) + " / " + Recherche.dureeLisible(lecteur.item.duree)
                    : root.infosAudio && root.infosAudio.duree > 0 ? Recherche.dureeLisible(root.infosAudio.duree) : ""
                  color: root.audioEnLecture ? root.accent : root.foreground
                  opacity: root.audioEnLecture ? 1 : 0.7
                  elide: Text.ElideNone
                }
              }
            }

            // Un clic hors du menu le referme.
            MouseArea {
              anchors.fill: parent
              z: 9
              visible: root.menuOuvert || root.formulaire !== ""
              onClicked: {
                root.fermerFormulaire()
                root.confirmationPour = ""
                root.menuOuvert = false
              }
            }

            // Menu d'actions : une carte au bas du volet, le fichier reste visible au-dessus.
            Rectangle {
              id: menuActions
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              z: 10
              visible: root.menuOuvert
              height: menuColonne.implicitHeight + 2 * Style.spacing.xl
              radius: root.cornerRadius
              color: root.background
              border.width: 1
              border.color: root.selectedBorder

              MouseArea { anchors.fill: parent; onClicked: {} }

              Column {
                id: menuColonne
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.spacing.xl
                spacing: Style.space(2)

                Intertitre {
                  width: parent.width
                  leftPadding: Style.spacing.md
                  bottomPadding: Style.spacing.md
                  text: root.confirmationPour !== "" ? strings.t("action." + root.confirmationPour) : strings.t("menu.title")
                }

                // Confirmation : à la place des actions, l'avertissement ; les touches sont au pied.
                Texte {
                  width: parent.width
                  leftPadding: Style.spacing.md
                  rightPadding: Style.spacing.md
                  visible: root.confirmationPour !== ""
                  text: strings.t("confirm.title")
                  color: Commons.Color.urgent
                  font.pixelSize: Style.font.title
                  elide: Text.ElideNone
                  wrapMode: Text.WordWrap
                }

                Texte {
                  width: parent.width
                  leftPadding: Style.spacing.md
                  rightPadding: Style.spacing.md
                  topPadding: Style.spacing.sm
                  bottomPadding: Style.spacing.md
                  visible: root.confirmationPour !== ""
                  text: strings.t("confirm.body")
                  opacity: 0.8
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
                    height: Style.font.title + Style.spacing.controlPaddingY * 2 + Style.space(2)
                    radius: root.cornerRadius
                    color: active ? root.selectedBackground : "transparent"
                    border.width: active ? 1 : 0
                    border.color: root.selectedBorder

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
                    // Les actions sur le fichier ont leur propre raccourci : le menu le rappelle.
                    Texte {
                      anchors.right: parent.right
                      anchors.rightMargin: Style.spacing.md
                      anchors.verticalCenter: parent.verticalCenter
                      visible: text !== ""
                      text: ({ copier: "Ctrl C", nommer: "F2", deplacer: "Ctrl D", corbeille: strings.t("key.delete") })[ligneAction.modelData] || ""
                      color: ligneAction.active ? root.selectedText : root.foreground
                      opacity: 0.5
                      font.pixelSize: Style.font.bodySmall
                      elide: Text.ElideNone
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

            // Formulaire : le nouveau nom, ou le dossier d'arrivée, au bas du volet.
            Rectangle {
              id: carteFormulaire
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              z: 10
              visible: root.formulaire !== ""
              // Au moins la hauteur de la fiche, pour la couvrir sans en couper le texte.
              height: Math.max(fiche.height, formulaireColonne.implicitHeight + 2 * Style.spacing.xl)
              radius: root.cornerRadius
              color: root.background
              border.width: 1
              border.color: root.selectedBorder

              MouseArea { anchors.fill: parent; onClicked: champFormulaire.forceActiveFocus() }

              Column {
                id: formulaireColonne
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.spacing.xl
                spacing: Style.space(4)

                Intertitre {
                  width: parent.width
                  bottomPadding: Style.spacing.sm
                  text: root.formulaire !== "" ? strings.t("form." + root.formulaire) : ""
                }

                Rectangle {
                  width: parent.width
                  height: root.headerHeight
                  radius: root.cornerRadius
                  color: root.voile
                  border.width: 1
                  border.color: root.formulaireErreur !== "" ? Commons.Color.urgent : root.selectedBorder

                  TextInput {
                    id: champFormulaire
                    anchors.left: parent.left
                    anchors.leftMargin: Style.spacing.xl
                    anchors.right: suffixe.left
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    color: root.foreground
                    selectionColor: Util.alpha(root.accent, 0.35)
                    selectedTextColor: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                    onTextEdited: {
                      root.formulaireErreur = ""
                      root.proposerDossiers()
                    }
                    Keys.onPressed: function(event) {
                      var n = root.dossiersTrouves.length
                      if (event.key === Qt.Key_Escape) root.fermerFormulaire()
                      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (!event.isAutoRepeat) root.validerFormulaire()
                      }
                      else if (event.key === Qt.Key_Up && n > 0) root.dossierIndex = (root.dossierIndex - 1 + n) % n
                      else if (event.key === Qt.Key_Down && n > 0) root.dossierIndex = (root.dossierIndex + 1) % n
                      else if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) return
                      event.accepted = true
                    }
                  }
                  Texte {
                    anchors.fill: champFormulaire
                    visible: root.formulaire === "deplacer" && champFormulaire.text === ""
                    text: strings.t("form.dossier")
                    opacity: 0.45
                    font.pixelSize: Style.font.title
                    elide: Text.ElideRight
                  }
                  // L'extension est gardée telle quelle : elle ne se modifie pas.
                  Texte {
                    id: suffixe
                    anchors.right: parent.right
                    anchors.rightMargin: Style.spacing.xl
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.formulaireExtension
                    opacity: 0.55
                    font.pixelSize: Style.font.title
                    elide: Text.ElideNone
                  }
                }

                Texte {
                  width: parent.width
                  topPadding: Style.spacing.sm
                  visible: text !== ""
                  text: root.formulaireErreur !== "" ? root.formulaireErreur
                    : root.formulaire === "deplacer" && root.dossiersTrouves.length === 0 && !lectureDossiers.running
                      ? strings.t("form.aucun") : ""
                  color: root.formulaireErreur !== "" ? Commons.Color.urgent : root.foreground
                  elide: Text.ElideNone
                  wrapMode: Text.WordWrap
                }

                Repeater {
                  model: root.formulaire === "deplacer" ? root.dossiersTrouves : []

                  delegate: Rectangle {
                    id: ligneDossier
                    required property int index
                    required property string modelData
                    readonly property bool active: index === root.dossierIndex

                    width: parent.width
                    height: Style.font.body + Style.spacing.controlPaddingY * 2 + Style.space(2)
                    radius: root.cornerRadius
                    color: active ? root.selectedBackground : "transparent"
                    border.width: active ? 1 : 0
                    border.color: root.selectedBorder

                    Texte {
                      anchors.fill: parent
                      anchors.leftMargin: Style.spacing.md
                      anchors.rightMargin: Style.spacing.md
                      verticalAlignment: Text.AlignVCenter
                      text: ligneDossier.modelData
                    }
                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onPositionChanged: root.dossierIndex = ligneDossier.index
                      onClicked: {
                        root.dossierIndex = ligneDossier.index
                        root.validerFormulaire()
                      }
                    }
                  }
                }
              }
            }
          }
        }

        // Le pied : les touches du moment, toujours au même endroit.
        Item {
          id: pied
          anchors.bottom: parent.bottom
          width: parent.width
          height: root.footerHeight
          clip: true

          Rectangle { width: parent.width; height: 1; color: root.trait }

          Row {
            anchors.left: parent.left
            anchors.leftMargin: Style.spacing.md
            anchors.bottom: parent.bottom
            spacing: Style.spacing.huge
            readonly property bool enConfirmation: root.confirmationPour !== ""
            readonly property bool enMenu: root.menuOuvert && !enConfirmation
            readonly property bool enFormulaire: root.formulaire !== ""
            readonly property bool enMessage: root.message !== "" && !root.menuOuvert && !enConfirmation && !enFormulaire
            readonly property bool enListe: !root.menuOuvert && !enConfirmation && !enFormulaire && !enMessage && root.selection !== null

            // Ce qui vient d'être fait, et comment revenir en arrière.
            Texte {
              anchors.verticalCenter: parent.verticalCenter
              visible: parent.enMessage
              width: Math.min(implicitWidth, pied.width * 0.7)
              text: root.message
              color: root.messageErreur ? Commons.Color.urgent : root.accent
            }
            Touche { visible: parent.enMessage && !root.messageErreur && root.annulations.length > 0; touches: "Ctrl Z"; effet: strings.t("key.undo") }

            Touche { visible: parent.enListe; touches: strings.t("key.enter"); effet: strings.t("key.open") }
            Touche { visible: parent.enListe; touches: "Ctrl " + strings.t("key.enter"); effet: strings.t("key.reveal") }
            Touche { visible: parent.enListe; touches: "Alt " + strings.t("key.enter"); effet: strings.t("key.actions") }
            Touche {
              visible: parent.enListe && Recherche.seLit(root.genreSelection)
              touches: "Tab"
              effet: root.lecturePour !== "" ? strings.t("key.stop") : strings.t("key.play")
            }
            Touche { visible: parent.enListe; touches: "F2"; effet: strings.t("key.rename") }
            Touche { visible: parent.enListe; touches: "Ctrl D"; effet: strings.t("key.move") }
            Touche { visible: parent.enListe; touches: strings.t("key.delete"); effet: strings.t("key.trash") }

            Touche { visible: parent.enFormulaire && root.formulaire === "deplacer"; touches: "↑ ↓"; effet: strings.t("key.choose") }
            Touche {
              visible: parent.enFormulaire
              touches: strings.t("key.enter")
              effet: strings.t(root.formulaire === "deplacer" ? "key.move" : "key.rename")
            }
            Touche { visible: parent.enMenu; touches: "↑ ↓"; effet: strings.t("key.choose") }
            Touche { visible: parent.enMenu; touches: strings.t("key.enter"); effet: strings.t("key.run") }
            Touche { visible: parent.enConfirmation; touches: strings.t("key.enter"); effet: strings.t("key.continue") }
          }

          Touche {
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.md
            anchors.bottom: parent.bottom
            touches: "Esc"
            effet: root.menuOuvert || root.confirmationPour !== "" || root.formulaire !== "" ? strings.t("key.back")
                 : root.filterText || root.filtre !== "tout" ? strings.t("key.clear") : strings.t("key.close")
          }
        }
      }
    }

    // L'aperçu en grand, sur presque tout l'écran.
    Rectangle {
      id: grand
      anchors.fill: parent
      visible: root.grandOuvert
      color: Util.alpha(root.background, 0.93)

      MouseArea { anchors.fill: parent; onClicked: root.grandOuvert = false }

      Image {
        id: grandImage
        anchors.top: parent.top
        anchors.bottom: grandPied.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Style.spacing.xxl
        source: root.grandOuvert ? root.grandSource : ""
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        // La page précédente reste affichée pendant que la suivante se charge.
        retainWhileLoading: true
        cache: false
        smooth: true
        mipmap: true
      }

      Row {
        id: grandPied
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.spacing.xxl
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.spacing.huge

        Texte {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, grand.width * 0.4)
          text: root.nomDe(root.grandChemin)
        }
        Texte {
          anchors.verticalCenter: parent.verticalCenter
          visible: root.grandPages > 1
          text: strings.t("large.page").arg(root.grandPage).arg(root.grandPages)
          color: root.accent
          elide: Text.ElideNone
        }
        Touche { visible: root.grandPages > 1; touches: "← →"; effet: strings.t("key.page") }
        Touche { touches: strings.t("key.enter"); effet: strings.t("key.open") }
        Touche { touches: "Esc"; effet: strings.t("key.back") }
      }
    }
  }
}
