// node --test tests/ — charge Search.js (fonctions globales, comme dans Quickshell).
const { test } = require('node:test')
const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')
const vm = require('node:vm')
const path = require('node:path')

const R = {}
vm.createContext(R)
vm.runInContext(readFileSync(path.join(__dirname, '../Search.js'), 'utf8'), R)

const liste = [
  '500\t10\tnotes.txt\t~',
  '400\t2073402\tIMG_0042.HEIC\t~/Downloads',
  '300\t20\tgrimg-test.png\t~/Pictures',
  '200\t30\trapport.pdf\t~/Documents/img',
  '100\t40\timg_ancien.jpg\t~/Pictures',
  '90\t50\tÉvénement.odt\t~/Documents'
].join('\n') + '\n'
const entrees = R.lire(liste)
// Tableaux recopiés : ceux du contexte vm ne sont pas « égaux » à ceux du test.
const noms = (r) => Array.from(r.lignes, (e) => e.nom)

test('lire : une entrée par ligne valide, lignes mal formées ignorées', () => {
  assert.equal(entrees.length, 6)
  assert.equal(R.lire('abc\n1\t2\tnom\n\n1\t2\t\t~\n').length, 0)
  assert.equal(entrees[1].nom, 'IMG_0042.HEIC')
  assert.equal(entrees[1].taille, 2073402)
  assert.equal(entrees[1].dossier, '~/Downloads')
})

test('filtrer : sans recherche, les plus récents dans l’ordre de la liste', () => {
  const r = R.filtrer(entrees, '  ', 3)
  assert.deepEqual(noms(r), ['notes.txt', 'IMG_0042.HEIC', 'grimg-test.png'])
  assert.equal(r.total, 6)
})

test('filtrer : « img » donne d’abord les noms qui commencent par img, sans tenir compte de la casse', () => {
  const r = R.filtrer(entrees, 'img', 50)
  assert.deepEqual(noms(r), ['IMG_0042.HEIC', 'img_ancien.jpg', 'grimg-test.png', 'rapport.pdf'])
  assert.equal(r.total, 4)
})

test('filtrer : un fichier ancien qui commence par la recherche passe avant un récent qui la contient', () => {
  const r = R.filtrer(entrees, 'IMG', 50)
  assert.ok(noms(r).indexOf('img_ancien.jpg') < noms(r).indexOf('grimg-test.png'))
})

test('filtrer : tous les mots doivent correspondre, dans le nom ou le dossier', () => {
  assert.deepEqual(noms(R.filtrer(entrees, 'img downloads', 50)), ['IMG_0042.HEIC'])
  assert.deepEqual(noms(R.filtrer(entrees, 'img pictures', 50)), ['img_ancien.jpg', 'grimg-test.png'])
  assert.equal(R.filtrer(entrees, 'img introuvable', 50).total, 0)
})

test('filtrer : les accents ne comptent pas', () => {
  assert.deepEqual(noms(R.filtrer(entrees, 'evenement', 50)), ['Événement.odt'])
  assert.deepEqual(noms(R.filtrer(entrees, 'ÉVÉ', 50)), ['Événement.odt'])
})

test('filtrer : la limite coupe la liste mais pas le total, et garde les meilleurs', () => {
  const r = R.filtrer(entrees, 'img', 2)
  assert.deepEqual(noms(r), ['IMG_0042.HEIC', 'img_ancien.jpg'])
  assert.equal(r.total, 4)
})

test('filtrer : un texte en forme de balise est cherché tel quel', () => {
  const e = R.lire('1\t1\t<img src=x>.txt\t~\n')
  assert.deepEqual(noms(R.filtrer(e, '<img', 5)), ['<img src=x>.txt'])
})

test('chemin : dossier personnel et sous-dossier', () => {
  assert.equal(R.chemin(entrees[0], '/maison/u'), '/maison/u/notes.txt')
  assert.equal(R.chemin(entrees[1], '/maison/u'), '/maison/u/Downloads/IMG_0042.HEIC')
})

test('genre : d’après l’extension, sans tenir compte de la casse', () => {
  assert.equal(R.genre('IMG_0042.HEIC'), 'image')
  assert.equal(R.genre('a.b.PDF'), 'pdf')
  assert.equal(R.genre('IMG_0043.mov'), 'video')
  assert.equal(R.genre('Main Theme.opus'), 'audio')
  assert.equal(R.genre('a.MP3'), 'audio')
  assert.equal(R.genre('notes.txt'), 'autre')
  assert.equal(R.genre('sans-extension'), 'autre')
  assert.equal(R.genre('.png'), 'autre')
})

test('icone : un glyphe par genre', () => {
  const vus = new Set(['image', 'pdf', 'video', 'audio', 'autre'].map(R.icone))
  assert.equal(vus.size, 5)
  assert.equal(R.icone('inconnu'), R.icone('autre'))
})

test('taille : valeur arrondie, décimales et rang de l’unité', () => {
  const t = (o) => { const r = R.taille(o); return [r.valeur, r.decimales, r.rang] }
  assert.deepEqual(t(12), [12, 0, 0])
  assert.deepEqual(t(564427), [564, 0, 1])
  assert.deepEqual(t(2073402), [2.1, 1, 2])
  assert.deepEqual(t(205657398), [206, 0, 2])
  assert.deepEqual(t(-5), [0, 0, 0])
})

test('aMiniature et seLit : image et PDF en miniature, vidéo les deux, audio lu seulement', () => {
  assert.deepEqual(['image', 'pdf', 'video', 'audio', 'autre'].map(R.aMiniature), [true, true, true, false, false])
  assert.deepEqual(['image', 'pdf', 'video', 'audio', 'autre'].map(R.seLit), [false, false, true, true, false])
})

test('dureeLisible', () => {
  assert.equal(R.dureeLisible(0), '0:00')
  assert.equal(R.dureeLisible(7400), '0:07')
  assert.equal(R.dureeLisible(225000), '3:45')
  assert.equal(R.dureeLisible(3723000), '1:02:03')
  assert.equal(R.dureeLisible(-1), '0:00')
})

const ACTIONS_DOCUMENT = ['copier', 'nommer', 'deplacer', 'corbeille', 'resumer', 'expliquer', 'traduire', 'renommer', 'question']

test('actions : image', () => {
  assert.deepEqual(Array.from(R.actions('image')), ['copier', 'nommer', 'deplacer', 'corbeille', 'decrire', 'texte', 'renommer', 'question'])
})

test('actions : pdf et autre', () => {
  assert.deepEqual(Array.from(R.actions('pdf')), ACTIONS_DOCUMENT)
  assert.deepEqual(Array.from(R.actions('autre')), ACTIONS_DOCUMENT)
})

test('actions : vidéo et audio', () => {
  assert.deepEqual(Array.from(R.actions('video')), ['copier', 'nommer', 'deplacer', 'corbeille', 'renommer', 'question'])
  assert.deepEqual(Array.from(R.actions('audio')), ['copier', 'nommer', 'deplacer', 'corbeille', 'renommer', 'question'])
})

test('actions : genre inconnu', () => {
  assert.deepEqual(Array.from(R.actions('bizarre')), ACTIONS_DOCUMENT)
})

test('actions : copier toujours en premier', () => {
  for (const g of ['image', 'pdf', 'video', 'audio', 'autre']) assert.equal(R.actions(g)[0], 'copier')
})

test('aConfirmer : fichier du dossier de téléchargements', () => {
  assert.equal(R.aConfirmer('~/Downloads', '~/Downloads'), true)
})

test('aConfirmer : sous-dossier des téléchargements', () => {
  assert.equal(R.aConfirmer('~/Downloads/archive/docs', '~/Downloads'), true)
})

test('aConfirmer : dossier au nom voisin non concerné', () => {
  assert.equal(R.aConfirmer('~/Downloads-anciens', '~/Downloads'), false)
  assert.equal(R.aConfirmer('~/Documents', '~/Downloads'), false)
})

test('aConfirmer : dossier de téléchargements traduit', () => {
  assert.equal(R.aConfirmer('~/Téléchargements', '~/Téléchargements'), true)
})

test('aConfirmer : téléchargements inconnus ou égaux au dossier personnel → rien', () => {
  assert.equal(R.aConfirmer('~/Documents', ''), false)
  assert.equal(R.aConfirmer('~/Documents', '~'), false)
})

test('telechargements : chemin absolu ramené à ~/…', () => {
  assert.equal(R.telechargements('/maison/moi/Downloads\n', '/maison/moi'), '~/Downloads')
  assert.equal(R.telechargements('/maison/moi/Téléchargements', '/maison/moi'), '~/Téléchargements')
})

test('telechargements : réponse vide, dossier personnel ou hors du dossier personnel → ~/Downloads', () => {
  assert.equal(R.telechargements('', '/maison/moi'), '~/Downloads')
  assert.equal(R.telechargements('/maison/moi\n', '/maison/moi'), '~/Downloads')
  assert.equal(R.telechargements('/mnt/dl', '/maison/moi'), '~/Downloads')
})

// Fautes de frappe.
test('tolerance : aucune faute sous 4 lettres, une de 4 à 7, deux à partir de 8', () => {
  assert.equal(R.tolerance('abc'), 0)
  assert.equal(R.tolerance('fact'), 1)
  assert.equal(R.tolerance('facture'), 1)
  assert.equal(R.tolerance('factures'), 2)
})

test('distance : insertion, suppression, substitution, inversion de voisines', () => {
  assert.equal(R.distance('facture', 'factrue', 2), 1)
  assert.equal(R.distance('rapport', 'raport', 2), 1)
  assert.equal(R.distance('rapport', 'rapporte', 2), 1)
  assert.equal(R.distance('chat', 'chot', 2), 1)
  assert.equal(R.distance('abc', 'abc', 2), 0)
})

test('distance : au-delà du maximum, renvoie maximum + 1', () => {
  assert.equal(R.distance('abc', 'xyz', 1), 2)
  assert.equal(R.distance('a', 'abcdefgh', 2), 3)
})

test('filtrer : un mot introuvable tel quel est repris avec une faute tolérée', () => {
  assert.deepEqual(noms(R.filtrer(entrees, 'raport', 10)), ['rapport.pdf'])
  assert.deepEqual(noms(R.filtrer(entrees, 'evenemnt', 10)), ['Événement.odt'])
})

test('filtrer : la tolérance vaut aussi pour un mot en cours de frappe', () => {
  assert.deepEqual(noms(R.filtrer(entrees, 'rapor', 10)), ['rapport.pdf'])
})

test('filtrer : un mot qui existe tel quel ne reçoit aucune tolérance', () => {
  const deux = R.lire('2\t1\tnotes.txt\t~\n1\t1\tmotes.txt\t~\n')
  assert.deepEqual(noms(R.filtrer(deux, 'notes', 10)), ['notes.txt'])
  assert.deepEqual(noms(R.filtrer(entrees, 'rapp', 10)), ['rapport.pdf'])
})

test('filtrer : pas de tolérance pour un mot court ni pour un mot sans voisin', () => {
  assert.equal(R.filtrer(entrees, 'imh', 10).total, 0)
  assert.equal(R.filtrer(entrees, 'xyzw', 10).total, 0)
})

test('filtrer : un mot exact et un mot fautif se combinent', () => {
  assert.deepEqual(noms(R.filtrer(entrees, 'documents raport', 10)), ['rapport.pdf'])
})

// Classement par usage.
const JOUR = 86400
test('usage : chaque ouverture compte, et perd la moitié de son poids en 30 jours', () => {
  const journal = [
    `${1700000000 - 30 * JOUR}\t/maison/moi/Documents/vieux.pdf`,
    `${1700000000}\t/maison/moi/Documents/neuf.pdf`,
    `${1700000000}\t/maison/moi/Documents/neuf.pdf`,
    `${1700000000}\t/maison/moi/racine.txt`
  ].join('\n') + '\n'
  const s = R.usage(journal, 1700000000, '/maison/moi')
  assert.equal(s['~/Documents/vieux.pdf'], 0.5)
  assert.equal(s['~/Documents/neuf.pdf'], 2)
  assert.equal(s['~/racine.txt'], 1)
})

test('usage : lignes mal formées et fichiers hors du dossier personnel ignorés', () => {
  const s = R.usage('abc\n\n12\t/ailleurs/x.txt\nx\t/maison/moi/a.txt\n5\t/maison/moi-bis/b.txt\n', 100, '/maison/moi')
  assert.deepEqual(Object.keys(s), [])
})

test('cle : dossier et nom réunis', () => {
  assert.equal(R.cle(entrees[1]), '~/Downloads/IMG_0042.HEIC')
  assert.equal(R.cle(entrees[0]), '~/notes.txt')
})

test('filtrer : dans un groupe, les fichiers utilisés passent devant, par score', () => {
  const r = R.filtrer(entrees, 'img', 10, { '~/Pictures/img_ancien.jpg': 2 })
  assert.deepEqual(noms(r), ['img_ancien.jpg', 'IMG_0042.HEIC', 'grimg-test.png', 'rapport.pdf'])
  const deux = R.filtrer(entrees, 'img', 10, { '~/Pictures/img_ancien.jpg': 1, '~/Downloads/IMG_0042.HEIC': 3 })
  assert.deepEqual(noms(deux).slice(0, 2), ['IMG_0042.HEIC', 'img_ancien.jpg'])
})

test('filtrer : l\'usage ne fait pas sortir un fichier de son groupe', () => {
  const r = R.filtrer(entrees, 'img', 10, { '~/Documents/img/rapport.pdf': 9 })
  assert.deepEqual(noms(r), ['IMG_0042.HEIC', 'img_ancien.jpg', 'grimg-test.png', 'rapport.pdf'])
})

test('filtrer : sans recherche, les fichiers utilisés d\'abord, puis les plus récents', () => {
  const r = R.filtrer(entrees, '', 3, { '~/Documents/img/rapport.pdf': 1 })
  assert.deepEqual(noms(r), ['rapport.pdf', 'notes.txt', 'IMG_0042.HEIC'])
  assert.equal(r.total, 6)
})

test('filtrer : un fichier utilisé n\'est pas coupé par la limite', () => {
  const r = R.filtrer(entrees, 'img', 1, { '~/Pictures/img_ancien.jpg': 1 })
  assert.deepEqual(noms(r), ['img_ancien.jpg'])
})

// Recherche dans le contenu.
test('motsContenu : mots normalisés, rien si aucun mot n\'a trois lettres', () => {
  assert.deepEqual(Array.from(R.motsContenu('La Facture')), ['la', 'facture'])
  assert.deepEqual(Array.from(R.motsContenu('ab cd')), [])
  assert.deepEqual(Array.from(R.motsContenu('  ')), [])
  assert.deepEqual(Array.from(R.motsContenu('Événement')), ['evenement'])
})

const parCle = R.indexer(entrees)
const sortieIndex = [
  '#\t12',
  'rapport.pdf\t~/Documents/img\t… le total de la facture …',
  'notes.txt\t~\tune note sur la facture',
  'disparu.txt\t~/Documents\tun fichier qui n\'est plus dans la liste',
  'ligne mal formée',
  'Événement.odt\t~/Documents\tfacture de la salle'
].join('\n') + '\n'

test('indexer : une entrée par clé', () => {
  assert.equal(parCle['~/Documents/img/rapport.pdf'].nom, 'rapport.pdf')
  assert.equal(parCle['~/notes.txt'].taille, 10)
})

test('fusionner : les fichiers trouvés par leur contenu suivent ceux trouvés par leur nom', () => {
  const parNom = R.filtrer(entrees, 'rapport', 10).lignes
  const r = R.fusionner(parNom, sortieIndex, parCle, 10)
  assert.deepEqual(noms(r), ['rapport.pdf', 'notes.txt', 'Événement.odt'])
  assert.equal(r.lignes[0].extrait, undefined)
  assert.equal(r.lignes[1].extrait, 'une note sur la facture')
  assert.equal(r.lignes[1].dossier, '~')
  assert.equal(r.lignes[2].date, 90)
  assert.equal(r.ajoutes, 2)
  assert.equal(r.restants, 12)
})

test('fusionner : un fichier absent de la liste n\'apparaît pas', () => {
  const r = R.fusionner([], sortieIndex, parCle, 10)
  assert.equal(noms(r).indexOf('disparu.txt'), -1)
  assert.equal(r.ajoutes, 3)
})

test('fusionner : respecte la limite et ne modifie pas les entrées de la liste', () => {
  const r = R.fusionner([], sortieIndex, parCle, 2)
  assert.deepEqual(noms(r), ['rapport.pdf', 'notes.txt'])
  assert.equal(parCle['~/notes.txt'].extrait, undefined)
})

test('fusionner : sortie vide ou sans première ligne → rien d\'ajouté, rien en attente', () => {
  const parNom = R.filtrer(entrees, 'rapport', 10).lignes
  const r = R.fusionner(parNom, '', parCle, 10)
  assert.deepEqual(noms(r), ['rapport.pdf'])
  assert.equal(r.restants, 0)
  assert.equal(r.ajoutes, 0)
})

// Aperçu des fichiers Markdown.
test('aTexte : les fichiers Markdown ont un aperçu de leur texte', () => {
  assert.equal(R.aTexte('LISEZ-MOI.md'), true)
  assert.equal(R.aTexte('notes.MARKDOWN'), true)
  assert.equal(R.aTexte('notes.txt'), false)
  assert.equal(R.aTexte('md'), false)
})

test('apercuMarkdown : le texte ordinaire est gardé tel quel', () => {
  const texte = '# Titre\n\nUn **mot** et un [lien](https://exemple.org).\n\n- un\n- deux\n'
  assert.equal(R.apercuMarkdown(texte, 100), texte)
})

// Z = espace sans chasse : invisible à l'affichage, il empêche « < » d'ouvrir une balise et
// « ![ » d'inclure une image, y compris dans les blocs de code (qui restent lisibles).
const Z = '\u200B'

test('apercuMarkdown : une image n\'est pas chargée, son lien reste lisible', () => {
  assert.equal(R.apercuMarkdown('![logo](https://exemple.org/suivi.png)', 100), `!${Z}[logo](https://exemple.org/suivi.png)`)
  assert.equal(R.apercuMarkdown('![logo][ref]', 100), `!${Z}[logo][ref]`)
})

test('apercuMarkdown : aucun chevron ne peut ouvrir une balise HTML', () => {
  assert.equal(R.apercuMarkdown('<img src="https://exemple.org/x.png">', 100), `<${Z}img src="https://exemple.org/x.png">`)
  assert.equal(R.apercuMarkdown('a </div> <!-- x --> <?php', 100), `a <${Z}/div> <${Z}!-- x --> <${Z}?php`)
  assert.equal(R.apercuMarkdown('`<b>` et ```\n<i>', 100), `\`<${Z}b>\` et \`\`\`\n<${Z}i>`)
  assert.equal(R.apercuMarkdown('<<img>', 100).indexOf('<i'), -1)
})

test('apercuMarkdown : limité à un nombre de lignes, bloc de code refermé', () => {
  assert.equal(R.apercuMarkdown('a\nb\nc\nd', 2), 'a\nb\n\n…')
  assert.equal(R.apercuMarkdown('```\nx\ny\n```', 2), '```\nx\n```\n\n…')
  assert.equal(R.apercuMarkdown('~~~\nx\n~~~\ny\nz', 4), '~~~\nx\n~~~\ny\n\n…')
  assert.equal(R.apercuMarkdown('a\nb\n', 2), 'a\nb\n')
  assert.equal(R.apercuMarkdown('', 10), '')
})

test('groupe : habitués et récents sans recherche, nom et contenu avec', () => {
  const e = entrees[0]
  assert.equal(R.groupe(e, '', {}), 'recents')
  assert.equal(R.groupe(e, '  ', { [R.cle(e)]: 0.4 }), 'habitues')
  assert.equal(R.groupe(e, 'notes', { [R.cle(e)]: 0.4 }), 'nom')
  assert.equal(R.groupe({ ...e, extrait: 'un passage' }, 'notes', {}), 'contenu')
})

test('surligner : les passages trouvés en gras, accents et casse ignorés', () => {
  assert.equal(R.surligner('Événement.odt', 'evene'), '<b>Événe</b>ment.odt')
  assert.equal(R.surligner('IMG_0042.HEIC', 'img heic'), '<b>IMG</b>_0042.<b>HEIC</b>')
  assert.equal(R.surligner('notes.txt', ''), 'notes.txt')
  assert.equal(R.surligner('notes.txt', 'absent'), 'notes.txt')
  // Nom écrit avec des accents détachés (NFD), comme certains disques les rendent.
  assert.equal(R.surligner('Ev́ènement', 'eve'), '<b>Ev́è</b>nement')
})

test('surligner : un nom en forme de balise reste du texte', () => {
  const piege = '<img src="https://example.invalid/t">&amp;.png'
  const rendu = R.surligner(piege, 'img')
  assert.equal(rendu, '&lt;<b>img</b> src="https://example.invalid/t"&gt;&amp;amp;.png')
  assert.ok(!/<(?!\/?b>)/.test(rendu), 'aucune autre balise que <b>')
  assert.ok(!/<(?!\/?b>)/.test(R.surligner('<b onclick=x>a</b><script>', 'script')))
})

test('etiquette : l’extension en capitales, ou rien', () => {
  assert.equal(R.etiquette('rapport.PDF'), 'PDF')
  assert.equal(R.etiquette('archive.tar.gz'), 'GZ')
  assert.equal(R.etiquette('sans-extension'), '')
  assert.equal(R.etiquette('notes.unelongueextension'), '')
})

test('aTexte : Markdown et documents bureautiques ; texteSimple pour les seconds', () => {
  assert.ok(R.aTexte('notes.md') && !R.texteSimple('notes.md'))
  assert.ok(R.aTexte('Lettre.DOCX') && R.texteSimple('Lettre.DOCX'))
  assert.ok(R.aTexte('tableau.ods') && R.texteSimple('tableau.ods'))
  assert.ok(!R.aTexte('notes.txt') && !R.texteSimple('notes.txt'))
})

test('apercuSimple : paragraphes nettoyés, coupés au-delà de la limite', () => {
  assert.equal(R.apercuSimple('  Un   titre \n\n\n\tPremier paragraphe.\n', 80), 'Un titre\n\nPremier paragraphe.')
  assert.equal(R.apercuSimple('a\nb\nc', 2), 'a\n\nb\n\n…')
  assert.equal(R.apercuSimple('', 80), '')
})

test('etiquettes : durée et étiquettes, quelle que soit la casse des clés', () => {
  const infos = R.etiquettes('duration=183.42\nTAG:TITLE=Le titre\nTAG:artist=Elle\nTAG:title=Autre\nbruit\n')
  assert.equal(infos.duree, 183420)
  assert.equal(infos.titre, 'Le titre')
  assert.equal(infos.artiste, 'Elle')
  assert.equal(infos.album, '')
  assert.equal(R.etiquettes('duration=N/A\n').duree, 0)
  assert.equal(R.etiquettes('TAG:title=' + 'x'.repeat(500)).titre.length, 200)
})

test('actionIA : les actions sur le fichier ne passent pas par l\'IA', () => {
  assert.deepEqual(Array.from(R.actions('pdf')).filter((a) => !R.actionIA(a)), ['copier', 'nommer', 'deplacer', 'corbeille'])
})

test('fusionner : le contenu passe avant les dossiers, même quand ils remplissent la liste', () => {
  const es = R.lire(['3\t1\tstationnement.md\t~', ...Array.from({ length: 300 }, (_, i) => `2\t1\tf${i}.txt\t~/Stationnement`), '1\t1\tarret.pdf\t~/Autre'].join('\n'))
  const parNom = R.filtrer(es, 'stationnement', 200, {})
  assert.equal(parNom.place, 1)
  const sortie = '#\t0\narret.pdf\t~/Autre\tle stationnement\nf7.txt\t~/Stationnement\tau stationnement\nstationnement.md\t~\tx\n'
  const r = R.fusionner(parNom.lignes, sortie, R.indexer(es), 200, parNom.place)
  assert.deepEqual(Array.from(r.lignes.slice(0, 4)).map((e) => e.nom), ['stationnement.md', 'arret.pdf', 'f7.txt', 'f0.txt'])
  assert.equal(r.ajoutes, 1)
  assert.equal(r.inseres, 2)
  assert.equal(r.lignes.filter((e) => e.nom === 'f7.txt').length, 1)
  const g = (e) => R.groupe(e, 'stationnement', {})
  assert.deepEqual(Array.from(r.lignes.slice(0, 4)).map(g), ['nom', 'contenu', 'contenu', 'dossier'])
  assert.equal(R.groupe(es[0], 'stationement', {}), 'proche')
})

test('parFiltre et critere : extensions sans égard à la casse, sept jours', () => {
  const jour = 86400, m = 100 * jour
  const es = R.lire([`${m}\t1\tA.PDF\t~`, `${m - 6 * jour}\t1\tb.md\t~`, `${m - 8 * jour}\t1\tpdf\t~`, `${m - 9 * jour}\t1\tc.docx\t~`].join('\n'))
  const f = (x) => Array.from(R.parFiltre(es, x, m)).map((e) => e.nom)
  assert.deepEqual(f('tout'), ['A.PDF', 'b.md', 'pdf', 'c.docx'])
  assert.deepEqual(f('pdf'), ['A.PDF'])
  assert.deepEqual(f('markdown'), ['b.md'])
  assert.deepEqual(f('bureautique'), ['c.docx'])
  assert.deepEqual(f('recents'), ['A.PDF', 'b.md'])
  assert.equal(R.critere('markdown', m).extensions, 'md,markdown')
  assert.equal(R.critere('recents', m).depuis, String(93 * jour))
  assert.equal(R.critere('tout', m).extensions + R.critere('tout', m).depuis, '')
})

test('filtreVoisin : en boucle', () => {
  assert.equal(R.filtreVoisin('tout', 1), 'pdf')
  assert.equal(R.filtreVoisin('tout', -1), 'recents')
  assert.equal(R.filtreVoisin('recents', 1), 'tout')
})

test('decouperNom : extension gardée', () => {
  const d = (n) => { const x = R.decouperNom(n); return [x.base, x.extension] }
  assert.deepEqual(d('rapport.v2.pdf'), ['rapport.v2', '.pdf'])
  assert.deepEqual(d('a.tar.gz'), ['a', '.tar.gz'])
  assert.deepEqual(d('LISEZMOI'), ['LISEZMOI', ''])
  assert.deepEqual(d('Mr. Smith'), ['Mr. Smith', ''])
})

test('nomCompose : noms acceptés et refusés', () => {
  assert.equal(R.nomCompose(' été ', '.pdf'), 'été.pdf')
  for (const mauvais of ['', '  ', '.cache', 'a/b', 'a\nb']) assert.equal(R.nomCompose(mauvais, '.pdf'), '')
  assert.equal(R.nomCompose('é'.repeat(125), '.pdf').length, 129)
  assert.equal(R.nomCompose('é'.repeat(126), '.pdf'), '')
})

test('filtrerDossiers : rang, récents, dossier actuel écarté', () => {
  const ds = R.lireDossiers('~\n~/Documents\n~/Documents/Clients\n~/Documents/Clients/Été\n~/Vieux/mes clients\n')
  const es = R.lire('5\t1\ta\t~/Vieux/mes clients\n4\t1\tb\t~/Documents\n')
  const f = (q, actuel) => Array.from(R.filtrerDossiers(ds, q, 9, es, actuel))
  assert.deepEqual(f('clients', '~'), ['~/Documents/Clients', '~/Vieux/mes clients', '~/Documents/Clients/Été'])
  assert.deepEqual(f('ete clients', ''), ['~/Documents/Clients/Été'])
  assert.deepEqual(f('', '~/Documents'), ['~/Vieux/mes clients', '~', '~/Documents/Clients', '~/Documents/Clients/Été'])
  assert.deepEqual(f('zzz', ''), [])
})

test('resultatOperation : réussite, erreurs, réponse vide', () => {
  assert.equal(R.resultatOperation('ok\n/h/a b\n').chemin, '/h/a b')
  assert.equal(R.resultatOperation('erreur\nexiste\n').code, 'existe')
  assert.equal(R.resultatOperation('').code, 'echec')
  assert.equal(R.resultatOperation('').ok, false)
})
