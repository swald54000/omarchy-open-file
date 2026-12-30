// Logique pure du panneau swald.files (pas d'accès aux fichiers ni à Qt) : lecture de la
// liste écrite par « open-file.sh --list », filtre et classement, genres et tailles.
// Testé sous node par tests/search.test.js.

// Minuscules sans accents : « Événement » et « evenement » se trouvent l'un l'autre.
function normaliser(texte) {
  return String(texte || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
    .replace(/œ/g, "oe").replace(/æ/g, "ae")
}

// Une ligne par fichier : date (secondes) TAB taille (octets) TAB nom TAB dossier (« ~ » ou « ~/… »),
// du plus récent au plus ancien. Les lignes mal formées sont ignorées.
function lire(texte) {
  var lignes = String(texte || "").split("\n")
  var entrees = []
  for (var i = 0; i < lignes.length; i++) {
    var champs = lignes[i].split("\t")
    if (champs.length !== 4 || !champs[2] || !champs[3]) continue
    entrees.push({
      date: parseInt(champs[0], 10) || 0,
      taille: parseInt(champs[1], 10) || 0,
      nom: champs[2],
      dossier: champs[3],
      cleNom: normaliser(champs[2]),
      cleDossier: normaliser(champs[3])
    })
  }
  return entrees
}

// Nombre de fautes de frappe pardonnées à un mot : aucune sous 4 lettres, une de 4 à 7,
// deux à partir de 8.
function tolerance(mot) {
  var n = String(mot).length
  return n < 4 ? 0 : n < 8 ? 1 : 2
}

// Distance d'édition entre deux textes : insertions, suppressions, substitutions et
// inversions de deux lettres voisines. Au-delà de « max », renvoie max + 1.
function distance(a, b, max) {
  a = String(a); b = String(b)
  if (Math.abs(a.length - b.length) > max) return max + 1
  var avant = null, ligne = [], i, j
  for (j = 0; j <= b.length; j++) ligne.push(j)
  for (i = 1; i <= a.length; i++) {
    var suivante = [i]
    var plusPetit = i
    for (j = 1; j <= b.length; j++) {
      var cout = a.charAt(i - 1) === b.charAt(j - 1) ? 0 : 1
      var d = Math.min(ligne[j] + 1, suivante[j - 1] + 1, ligne[j - 1] + cout)
      if (i > 1 && j > 1 && a.charAt(i - 1) === b.charAt(j - 2) && a.charAt(i - 2) === b.charAt(j - 1))
        d = Math.min(d, avant[j - 2] + 1)
      suivante.push(d)
      if (d < plusPetit) plusPetit = d
    }
    // Une inversion peut encore gagner une faute sur la ligne suivante.
    if (plusPetit > max + 1) return max + 1
    avant = ligne
    ligne = suivante
  }
  return Math.min(ligne[b.length], max + 1)
}

var SEPARATEURS = /[\s._\-\/\\()\[\]{},;:'"!?+=~@#&]+/

// Vrai si « mot » ressemble, à « marge » fautes près, à « jeton » ou à son début : « rapor »
// ressemble au début de « rapport ». La première lettre doit être la bonne (ou inversée avec
// la deuxième) : c'est la faute la plus rare, et l'exiger écarte presque tout sans calcul.
function ressemble(mot, jeton, marge) {
  var m = mot.length
  if (marge === 0 || jeton.length < m - marge) return false
  var p = mot.charAt(0)
  if (p !== jeton.charAt(0) && !(p === jeton.charAt(1) && mot.charAt(1) === jeton.charAt(0))) return false
  // Une seule table : sa dernière ligne donne la distance à chaque début du jeton.
  var b = jeton.length > m + marge ? jeton.slice(0, m + marge) : jeton
  var avant = null, ligne = [], i, j
  for (j = 0; j <= b.length; j++) ligne.push(j)
  for (i = 1; i <= m; i++) {
    var suivante = [i]
    for (j = 1; j <= b.length; j++) {
      var cout = mot.charAt(i - 1) === b.charAt(j - 1) ? 0 : 1
      var d = Math.min(ligne[j] + 1, suivante[j - 1] + 1, ligne[j - 1] + cout)
      if (i > 1 && j > 1 && mot.charAt(i - 1) === b.charAt(j - 2) && mot.charAt(i - 2) === b.charAt(j - 1))
        d = Math.min(d, avant[j - 2] + 1)
      suivante.push(d)
    }
    avant = ligne
    ligne = suivante
  }
  for (j = Math.max(1, m - marge); j <= b.length; j++)
    if (ligne[j] <= marge) return true
  return false
}

// Vrai si « mot » ressemble, à sa tolérance près, à un des mots de « cle » (nom ou dossier
// normalisé) ou à son début.
function proche(mot, cle) {
  var marge = tolerance(mot)
  var jetons = String(cle).split(SEPARATEURS)
  for (var i = 0; i < jetons.length; i++)
    if (jetons[i] && ressemble(mot, jetons[i], marge)) return true
  return false
}

// Mots distincts des noms et des dossiers de la liste, calculés à la première faute de
// frappe et gardés avec la liste ; chaque entrée garde aussi les siens (« jetons »). Chercher
// un mot fautif revient alors à le comparer une fois à chaque mot distinct, pas à chaque
// fichier.
function vocabulaire(entrees) {
  if (entrees.vocabulaire) return entrees.vocabulaire
  var vus = {}, parDossier = {}
  for (var i = 0; i < entrees.length; i++) {
    var e = entrees[i]
    var duDossier = parDossier[e.cleDossier]
    if (!duDossier) duDossier = parDossier[e.cleDossier] = e.cleDossier.split(SEPARATEURS).filter(function(t) { return t })
    e.jetons = e.cleNom.split(SEPARATEURS).filter(function(t) { return t }).concat(duDossier)
    for (var k = 0; k < e.jetons.length; k++) vus[e.jetons[k]] = true
  }
  entrees.vocabulaire = Object.keys(vus)
  return entrees.vocabulaire
}

// Mots de la liste qui ressemblent à « mot », sous forme d'ensemble (objet).
function voisins(mot, entrees) {
  var marge = tolerance(mot), mots = vocabulaire(entrees), proches = {}
  for (var i = 0; i < mots.length; i++)
    if (ressemble(mot, mots[i], marge)) proches[mots[i]] = true
  return proches
}

// « place » est le nombre de lignes trouvées par leur nom : les fichiers trouvés par leur
// contenu s'insèrent là, avant ceux dont seul le dossier répond (voir fusionner).
// Fichiers correspondant à la recherche, limités à « limite » lignes ; « total » compte tous
// ceux qui correspondent. Chaque mot doit figurer dans le nom ou le dossier. Classement : les
// noms qui commencent par le premier mot, puis ceux qui le contiennent, puis ceux trouvés par
// leur dossier, enfin ceux trouvés malgré une faute de frappe ; dans chaque groupe l'ordre de
// la liste (le plus récent d'abord) est gardé, après les fichiers déjà ouverts depuis le
// panneau (« scores », voir usage), du plus utilisé au moins utilisé. Une faute n'est
// pardonnée qu'à un mot qui ne figure tel quel dans aucun fichier. Sans recherche : les
// fichiers utilisés, puis les plus récents.
function filtrer(entrees, recherche, limite, scores) {
  var mots = normaliser(recherche).split(/\s+/).filter(function(m) { return m })
  var i, j, e
  var notes = scores || {}
  var aDesNotes = false
  for (var premiere in notes) { aDesNotes = true; break }

  if (mots.length === 0) {
    if (!aDesNotes) return { lignes: entrees.slice(0, limite), total: entrees.length }
    var tous = [[], []]
    for (i = 0; i < entrees.length; i++) {
      e = entrees[i]
      if (notes[cle(e)] > 0) tous[0].push(e)
      else if (tous[1].length < limite) tous[1].push(e)
    }
    return { lignes: parUsage(tous[0], notes).concat(tous[1]).slice(0, limite), total: entrees.length }
  }

  var fautifs = []
  for (j = 0; j < mots.length; j++) {
    var present = tolerance(mots[j]) === 0
    for (i = 0; i < entrees.length && !present; i++)
      present = entrees[i].cleNom.indexOf(mots[j]) >= 0 || entrees[i].cleDossier.indexOf(mots[j]) >= 0
    fautifs.push(!present)
  }

  // Par groupe : les fichiers utilisés (tous gardés, ils sont peu nombreux), puis les autres.
  var groupes = [[], [], [], []], utilises = [[], [], [], []]
  var total = 0, k
  for (i = 0; i < entrees.length; i++) {
    e = entrees[i]
    var garde = true, pardonne = false
    for (j = 0; j < mots.length && garde; j++) {
      if (fautifs[j]) {
        if (fautifs[j] === true) fautifs[j] = voisins(mots[j], entrees)
        garde = false
        for (k = 0; k < e.jetons.length && !garde; k++) garde = fautifs[j][e.jetons[k]] === true
        pardonne = pardonne || garde
      } else {
        garde = e.cleNom.indexOf(mots[j]) >= 0 || e.cleDossier.indexOf(mots[j]) >= 0
      }
    }
    if (!garde) continue
    total++
    var rang = pardonne ? 3 : e.cleNom.indexOf(mots[0]) === 0 ? 0 : dansLeNom(e, mots) ? 1 : 2
    if (aDesNotes && notes[cle(e)] > 0) utilises[rang].push(e)
    else if (groupes[rang].length < limite) groupes[rang].push(e)
  }
  var lignes = [], place = 0
  for (k = 0; k < 4; k++) {
    lignes = lignes.concat(parUsage(utilises[k], notes), groupes[k])
    if (k === 1) place = Math.min(limite, lignes.length)
  }
  return { lignes: lignes.slice(0, limite), total: total, place: place }
}

// Vrai si un des mots figure dans le nom de l'entrée, et pas seulement dans son dossier.
function dansLeNom(entree, mots) {
  return mots.some(function(m) { return entree.cleNom.indexOf(m) >= 0 })
}

// Clé d'une entrée dans les scores d'usage et l'index du contenu : dossier (« ~/… ») et nom.
function cle(entree) {
  return entree.dossier + "/" + entree.nom
}

// Entrées triées du score le plus fort au plus faible ; à score égal, l'ordre reçu est gardé.
function parUsage(liste, notes) {
  return liste.map(function(e, i) { return { e: e, i: i, note: notes[cle(e)] } })
    .sort(function(a, b) { return b.note - a.note || a.i - b.i })
    .map(function(x) { return x.e })
}

// Scores d'usage d'après le journal des ouvertures (« open-file.sh --usage » : une ligne
// « secondes TAB chemin absolu » par ouverture) : chaque ouverture vaut 1 le jour même et
// perd la moitié de son poids tous les 30 jours. Rend { "~/dossier/nom": score } ; les
// lignes mal formées et les fichiers hors du dossier personnel sont ignorés.
function usage(texte, maintenant, maison) {
  var racine = String(maison || "").replace(/\/+$/, "")
  var lignes = String(texte || "").split("\n")
  var notes = {}
  for (var i = 0; i < lignes.length; i++) {
    var tab = lignes[i].indexOf("\t")
    if (tab <= 0) continue
    var quand = lignes[i].slice(0, tab), chemin = lignes[i].slice(tab + 1)
    if (!/^[0-9]+$/.test(quand) || !racine || chemin.indexOf(racine + "/") !== 0) continue
    var age = Math.max(0, maintenant - parseInt(quand, 10))
    var nom = "~" + chemin.slice(racine.length)
    notes[nom] = (notes[nom] || 0) + Math.pow(0.5, age / 2592000)
  }
  return notes
}

// Chemin complet d'une entrée, « maison » étant le dossier personnel.
function chemin(entree, maison) {
  var dossier = entree.dossier === "~" ? maison : maison + entree.dossier.slice(1)
  return dossier + "/" + entree.nom
}

function extension(nom) {
  var point = String(nom).lastIndexOf(".")
  return point > 0 ? String(nom).slice(point + 1).toLowerCase() : ""
}

var IMAGES = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tif", "tiff", "svg", "heic", "heif", "avif", "jxl"]
var VIDEOS = ["mp4", "mov", "mkv", "webm", "avi", "m4v"]
var AUDIOS = ["opus", "mp3", "flac", "ogg", "oga", "m4a", "aac", "wav", "wma", "mka"]

// Genre d'un fichier d'après son extension : « image », « pdf », « video », « audio » ou
// « autre ». Les trois premiers ont une miniature (voir « open-file.sh --preview ») ; la
// vidéo et l'audio sont lus dans le panneau.
function genre(nom) {
  var ext = extension(nom)
  if (IMAGES.indexOf(ext) >= 0) return "image"
  if (ext === "pdf") return "pdf"
  if (VIDEOS.indexOf(ext) >= 0) return "video"
  if (AUDIOS.indexOf(ext) >= 0) return "audio"
  return "autre"
}

// Glyphe de la police d'icônes pour un genre.
function icone(nomGenre) {
  var points = { image: 0xF02E9, pdf: 0xF0226, video: 0xF0567, audio: 0xF075A, autre: 0xF0214 }
  return String.fromCodePoint(points[nomGenre] || points.autre)
}

// Taille arrondie pour l'affichage : valeur, nombre de décimales et rang de l'unité
// (0 = octets, 1 = kilo, 2 = méga…). 2073402 → { valeur: 2.1, decimales: 1, rang: 2 }.
function taille(octets) {
  var valeur = Math.max(0, Number(octets) || 0)
  var rang = 0
  while (valeur >= 1000 && rang < 4) { valeur /= 1000; rang++ }
  var decimales = rang === 0 || valeur >= 100 ? 0 : 1
  var facteur = decimales ? 10 : 1
  return { valeur: Math.round(valeur * facteur) / facteur, decimales: decimales, rang: rang }
}

function aMiniature(nomGenre) {
  return nomGenre === "image" || nomGenre === "pdf" || nomGenre === "video"
}

function seLit(nomGenre) {
  return nomGenre === "video" || nomGenre === "audio"
}

// Durée en millisecondes → « 0:07 », « 3:45 », « 1:02:03 ».
function dureeLisible(millisecondes) {
  var s = Math.max(0, Math.floor((Number(millisecondes) || 0) / 1000))
  var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), reste = s % 60
  var deux = function(n) { return (n < 10 ? "0" : "") + n }
  return h > 0 ? h + ":" + deux(m) + ":" + deux(reste) : m + ":" + deux(reste)
}

// Actions du menu qui portent sur le fichier lui-même, et la touche directe de chacune.
var ACTIONS_FICHIER = ["copier", "nommer", "deplacer", "corbeille"]

// Actions du menu (Alt+Entrée) pour un genre, dans l'ordre d'affichage. Chaque identifiant
// a son libellé (action.<id>) et, pour celles de l'IA, sa consigne (prompt.<id>).
function actions(nomGenre) {
  if (nomGenre === "image") return ACTIONS_FICHIER.concat(["decrire", "texte", "renommer", "question"])
  if (nomGenre === "video" || nomGenre === "audio") return ACTIONS_FICHIER.concat(["renommer", "question"])
  return ACTIONS_FICHIER.concat(["resumer", "expliquer", "traduire", "renommer", "question"])
}

function actionIA(id) {
  return ACTIONS_FICHIER.indexOf(id) < 0
}

// Un nom séparé de son extension, que le renommage garde : « a.tar.gz » → « a » et « .tar.gz ».
function decouperNom(nom) {
  var m = /^(.+?)((?:\.tar)?\.[^.\s]+)$/i.exec(String(nom))
  return m ? { base: m[1], extension: m[2] } : { base: String(nom), extension: "" }
}

// Nom composé dans le champ de renommage, ou « » s'il ne convient pas : vide, caché, avec une
// barre oblique ou un caractère de contrôle, ou de plus de 255 octets.
function nomCompose(base, extension) {
  var debut = String(base).trim()
  var nom = debut + extension
  if (!debut || nom.charAt(0) === "." || /[\/\x00-\x1f\x7f]/.test(nom)) return ""
  var octets = 0
  for (var i = 0; i < nom.length; i++) {
    var c = nom.charCodeAt(i)
    octets += c < 0x80 ? 1 : c < 0x800 ? 2 : c >= 0xd800 && c < 0xe000 ? 2 : 3
  }
  return octets <= 255 ? nom : ""
}

// Dossiers lus par « open-file.sh --dirs », un par ligne.
function lireDossiers(texte) {
  return String(texte || "").split("\n").filter(function(d) { return d }).map(function(d) {
    return { dossier: d, cle: normaliser(d), cleNom: normaliser(d.slice(d.lastIndexOf("/") + 1)) }
  })
}

// Dossiers proposés pour ranger un fichier : chaque mot doit figurer dans le chemin. D'abord
// ceux dont le nom commence par un des mots, puis ceux dont le nom en contient un, puis les
// autres ; à rang égal, ceux des fichiers les plus récents, puis les moins profonds. Le
// dossier actuel du fichier n'est pas proposé.
function filtrerDossiers(dossiers, recherche, limite, entrees, actuel) {
  var mots = normaliser(recherche).split(/\s+/).filter(function(m) { return m })
  var recents = {}, n = 0, i
  for (i = 0; i < entrees.length && n < 20; i++)
    if (recents[entrees[i].dossier] === undefined) recents[entrees[i].dossier] = n++
  var gardes = []
  for (i = 0; i < dossiers.length; i++) {
    var d = dossiers[i], rang = mots.length ? 2 : 0, garde = d.dossier !== actuel
    for (var k = 0; k < mots.length && garde; k++) {
      garde = d.cle.indexOf(mots[k]) >= 0
      var place = d.cleNom.indexOf(mots[k])
      if (place >= 0) rang = Math.min(rang, place === 0 ? 0 : 1)
    }
    if (!garde) continue
    var recent = recents[d.dossier]
    gardes.push({ dossier: d.dossier, rang: rang, recent: recent === undefined ? 99 : recent,
                  profondeur: d.dossier.split("/").length, i: i })
  }
  gardes.sort(function(a, b) { return a.rang - b.rang || a.recent - b.recent || a.profondeur - b.profondeur || a.i - b.i })
  return gardes.slice(0, limite).map(function(g) { return g.dossier })
}

// Réponse d'une opération sur un fichier : « ok » et le nouveau chemin, ou « erreur » et son
// code. Toute autre réponse est un échec.
function resultatOperation(texte) {
  var lignes = String(texte || "").split("\n")
  if (lignes[0] === "ok") return { ok: true, chemin: lignes[1] || "", code: "" }
  var connus = ["absent", "nom", "dossier", "existe"]
  return { ok: false, chemin: "", code: connus.indexOf(lignes[1]) >= 0 ? lignes[1] : "echec" }
}

// Dossier de téléchargements noté « ~/… », d'après la réponse de xdg-user-dir. Une réponse
// vide, le dossier personnel lui-même ou un dossier hors du dossier personnel ramènent à
// ~/Downloads : sinon tout ou rien ne demanderait confirmation.
function telechargements(reponse, maison) {
  var chemin = String(reponse || "").replace(/\n+$/, "").replace(/\/+$/, "")
  var racine = String(maison || "").replace(/\/+$/, "")
  if (!racine || chemin.indexOf(racine + "/") !== 0) return "~/Downloads"
  return "~" + chemin.slice(racine.length)
}

// Une action IA sur un fichier venu des téléchargements (ou d'un de leurs sous-dossiers)
// demande confirmation : son contenu vient d'ailleurs et peut chercher à orienter l'agent.
function aConfirmer(dossier, dossierTelechargements) {
  var t = String(dossierTelechargements || "")
  if (t === "" || t === "~") return false
  return dossier === t || String(dossier).indexOf(t + "/") === 0
}

// Filtres proposés sous la recherche, dans l'ordre d'affichage, et leurs extensions. « tout »
// et « recents » n'en ont pas ; « recents » garde les fichiers modifiés depuis sept jours.
var FILTRES = ["tout", "pdf", "markdown", "bureautique", "images", "medias", "recents"]
var EXTENSIONS_FILTRE = {
  pdf: ["pdf"],
  markdown: ["md", "markdown"],
  bureautique: ["docx", "odt", "ods", "odp", "xlsx", "pptx", "doc", "xls", "ppt", "rtf", "csv"],
  images: IMAGES,
  medias: VIDEOS.concat(AUDIOS)
}

// Ce que le filtre demande à l'index : extensions séparées par des virgules, date minimale.
function critere(filtre, maintenant) {
  return {
    extensions: (EXTENSIONS_FILTRE[filtre] || []).join(","),
    depuis: filtre === "recents" ? String(Math.floor(maintenant) - 7 * 86400) : ""
  }
}

// Les entrées que garde un filtre, dans l'ordre reçu.
function parFiltre(entrees, filtre, maintenant) {
  if (filtre === "recents") {
    var depuis = Math.floor(maintenant) - 7 * 86400
    return entrees.filter(function(e) { return e.date >= depuis })
  }
  var gardees = EXTENSIONS_FILTRE[filtre]
  if (!gardees) return entrees
  return entrees.filter(function(e) { return gardees.indexOf(extension(e.nom)) >= 0 })
}

// Le filtre voisin, en boucle : pas vaut 1 (suivant) ou -1 (précédent).
function filtreVoisin(filtre, pas) {
  var n = FILTRES.length
  return FILTRES[(Math.max(0, FILTRES.indexOf(filtre)) + pas + n) % n]
}

// Mots à chercher dans le contenu des fichiers (« index.sh --search »), normalisés ; aucun
// si la recherche n'a pas au moins un mot de trois lettres : trop de fichiers répondraient.
function motsContenu(recherche) {
  var mots = normaliser(recherche).split(/\s+/).filter(function(m) { return m })
  for (var i = 0; i < mots.length; i++)
    if (mots[i].length >= 3) return mots
  return []
}

// Les entrées de la liste rangées par clé, pour retrouver celles que nomme l'index.
function indexer(entrees) {
  var parCle = {}
  for (var i = 0; i < entrees.length; i++) parCle[cle(entrees[i])] = entrees[i]
  return parCle
}

// Ajoute aux fichiers trouvés par leur nom ou leur dossier (« lignesNom ») ceux que l'index a
// trouvés par leur contenu, « limite » au plus, à partir du rang « place » (la fin s'il n'est
// pas donné). « texte » est la sortie de « index.sh --search » : une première ligne « # TAB
// fichiers restant à indexer », puis « nom TAB dossier TAB extrait ». Un fichier déjà présent
// avant « place », ou absent de la liste (« parCle », voir indexer : l'index peut être en
// retard sur le disque), n'est pas ajouté ; un fichier présent après y est remplacé par sa
// ligne avec extrait, qui en dit plus. « inseres » compte les lignes placées, « ajoutes »
// celles qui n'étaient pas déjà là. Les lignes placées sont des copies portant l'extrait.
function fusionner(lignesNom, texte, parCle, limite, place) {
  var debut = place === undefined ? lignesNom.length : Math.min(place, lignesNom.length)
  var avant = lignesNom.slice(0, debut), apres = lignesNom.slice(debut)
  var presents = {}, ensuite = {}, places = [], restants = 0, ajoutes = 0, i
  for (i = 0; i < avant.length; i++) presents[cle(avant[i])] = true
  for (i = 0; i < apres.length; i++) ensuite[cle(apres[i])] = true

  var recues = String(texte || "").split("\n")
  for (i = 0; i < recues.length; i++) {
    var champs = recues[i].split("\t")
    if (champs[0] === "#" && champs.length === 2) {
      restants = parseInt(champs[1], 10) || 0
      continue
    }
    if (champs.length !== 3 || places.length >= limite) continue
    var nom = champs[1] + "/" + champs[0]
    var e = parCle[nom]
    if (!e || presents[nom]) continue
    presents[nom] = true
    places.push({ date: e.date, taille: e.taille, nom: e.nom, dossier: e.dossier,
      cleNom: e.cleNom, cleDossier: e.cleDossier, extrait: champs[2] })
    if (!ensuite[nom]) ajoutes++
  }
  var reste = apres.filter(function(e) { return !presents[cle(e)] })
  return { lignes: avant.concat(places, reste), restants: restants, ajoutes: ajoutes, inseres: places.length, place: debut }
}

// Documents bureautiques dont le volet d'aperçu montre le texte, sans mise en forme.
var BUREAUTIQUE = ["docx", "odt", "ods", "odp", "xlsx", "pptx"]

// Fichiers dont le volet d'aperçu montre le texte : le Markdown, mis en forme, et les
// documents bureautiques, en texte simple.
function aTexte(nom) {
  var ext = extension(nom)
  return ext === "md" || ext === "markdown" || BUREAUTIQUE.indexOf(ext) >= 0
}

function texteSimple(nom) {
  return BUREAUTIQUE.indexOf(extension(nom)) >= 0
}

// Début du texte d'un document, pour un Text en PlainText : lignes vides et blancs en trop
// retirés, « lignesMax » paragraphes au plus.
function apercuSimple(texte, lignesMax) {
  var lignes = String(texte || "").split("\n")
    .map(function(l) { return l.replace(/\s+/g, " ").trim() })
    .filter(function(l) { return l })
  if (lignes.length <= lignesMax) return lignes.join("\n\n")
  return lignes.slice(0, lignesMax).join("\n\n") + "\n\n…"
}

// Durée (millisecondes) et étiquettes d'un morceau d'après « open-file.sh --tags » : lignes
// « duration=12.5 », « TAG:title=… » ; la casse des clés varie d'un format à l'autre, et la
// première valeur trouvée est gardée. Les valeurs viennent du fichier : elles sont bornées.
function etiquettes(texte) {
  var infos = { duree: 0, titre: "", artiste: "", album: "" }
  var noms = { title: "titre", artist: "artiste", album: "album" }
  var lignes = String(texte || "").split("\n")
  for (var i = 0; i < lignes.length; i++) {
    var egal = lignes[i].indexOf("=")
    if (egal <= 0) continue
    var cle = lignes[i].slice(0, egal).toLowerCase().replace(/^tag:/, "")
    var valeur = lignes[i].slice(egal + 1).trim().slice(0, 200)
    if (cle === "duration") {
      var secondes = parseFloat(valeur)
      if (secondes > 0 && isFinite(secondes) && !infos.duree) infos.duree = Math.round(secondes * 1000)
    } else if (noms[cle] && valeur && !infos[noms[cle]]) {
      infos[noms[cle]] = valeur
    }
  }
  return infos
}

// Texte Markdown prêt à être affiché dans le panneau, limité à « lignesMax » lignes. Le
// fichier vient de n'importe où et l'affichage se fait dans le shell : rien ne doit être
// chargé ni interprété au-delà de la mise en forme. Un espace sans chasse, invisible, est
// glissé après chaque « < » (plus aucune balise HTML possible, donc aucune image ni aucun
// contenu distant) et entre « ! » et « [ » (une image incluse devient un simple lien).
function apercuMarkdown(texte, lignesMax) {
  var lignes = String(texte || "").replace(/</g, "<​").replace(/!\[/g, "!​[").split("\n")
  // « a\nb\n » compte deux lignes : le saut final n'en ouvre pas une troisième.
  var complet = lignes.length <= lignesMax || (lignes.length === lignesMax + 1 && lignes[lignesMax] === "")
  if (complet) return lignes.join("\n")

  // Coupé au milieu d'un bloc de code : il est refermé, pour que la suite s'affiche bien.
  var gardees = lignes.slice(0, lignesMax), ouvert = ""
  for (var i = 0; i < gardees.length; i++) {
    var cloture = /^ {0,3}(```|~~~)/.exec(gardees[i])
    if (!cloture) continue
    if (ouvert === "") ouvert = cloture[1]
    else if (ouvert === cloture[1]) ouvert = ""
  }
  if (ouvert !== "") gardees.push(ouvert)
  return gardees.join("\n") + "\n\n…"
}

// Groupe d'une ligne de la liste, pour ses intertitres. Sans recherche : les fichiers déjà
// ouverts d'ici (« habitues »), puis les autres, du plus récent au plus ancien (« recents »).
// Avec une recherche : trouvés par leur nom (« nom »), par leur contenu (« contenu », ceux qui
// portent un extrait), par leur seul dossier (« dossier »), ou malgré une faute (« proche »).
function groupe(entree, recherche, scores) {
  if (entree.extrait) return "contenu"
  var mots = normaliser(recherche).split(/\s+/).filter(function(m) { return m })
  if (mots.length > 0) {
    if (!mots.every(function(m) { return entree.cleNom.indexOf(m) >= 0 || entree.cleDossier.indexOf(m) >= 0 })) return "proche"
    return dansLeNom(entree, mots) ? "nom" : "dossier"
  }
  return scores && scores[cle(entree)] > 0 ? "habitues" : "recents"
}

// Texte sans danger dans un Text en StyledText : aucune balise du texte reçu n'y survit.
function echapper(texte) {
  return String(texte).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// Le nom d'un fichier avec, en gras, les passages qui répondent aux mots de la recherche
// (accents et casse ignorés, comme dans le filtre). Rend du StyledText : le nom est échappé,
// seules les balises <b> ajoutées ici s'y trouvent. Un mot retrouvé grâce à une faute
// pardonnée, ou dans le dossier, ne met rien en gras.
function surligner(nom, recherche) {
  var texte = String(nom || "")
  var mots = normaliser(recherche).split(/\s+/).filter(function(m) { return m })
  if (mots.length === 0) return echapper(texte)

  // La clé normalisée, et pour chacun de ses caractères sa place dans le nom d'origine
  // (un caractère peut en donner aucun, un accent détaché, ou plusieurs).
  var caracteres = Array.from(texte), clef = "", places = [], i, j
  for (i = 0; i < caracteres.length; i++) {
    var n = normaliser(caracteres[i])
    for (j = 0; j < n.length; j++) { clef += n.charAt(j); places.push(i) }
  }
  var gras = []
  for (i = 0; i < mots.length; i++) {
    var depuis = clef.indexOf(mots[i])
    while (depuis >= 0) {
      for (j = depuis; j < depuis + mots[i].length; j++) gras[places[j]] = true
      depuis = clef.indexOf(mots[i], depuis + 1)
    }
  }
  // Un accent détaché suit le sort de la lettre qu'il coiffe.
  for (i = 1; i < caracteres.length; i++)
    if (normaliser(caracteres[i]) === "" && gras[i - 1]) gras[i] = true

  var sortie = "", ouvert = false
  for (i = 0; i < caracteres.length; i++) {
    if (!!gras[i] !== ouvert) { sortie += ouvert ? "</b>" : "<b>"; ouvert = !ouvert }
    sortie += echapper(caracteres[i])
  }
  return sortie + (ouvert ? "</b>" : "")
}

// Extension d'un fichier en capitales, pour l'étiquette du volet d'aperçu : « PDF », « DOCX ».
// Rien si elle est absente ou trop longue pour en être une.
function etiquette(nom) {
  var ext = extension(nom)
  return /^[a-z0-9]{1,5}$/.test(ext) ? ext.toUpperCase() : ""
}
