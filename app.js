// app.js — cœur de l'appli : connexion, chargement des données, onglets, feuilles, petits outils
"use strict";

const App = {
  client: null,
  profil: null,                 // { role, prenom } de la personne connectée (admin, prof ou eleve)
  uid: null,                    // identifiant du compte connecté (steps privés)
  email: "",                    // e-mail du compte connecté (affiché dans le profil)
  donnees: donneesVides(),
  photos: new Map(),            // "chemin|modifie_le" → { url, expire } (liens signés, valables 1 h)
  onglets: {},
  ordreOnglets: [],
  ongletActif: "steps",
  feuilles: [],
  derniereLecture: 0,
  horsLigne: false,             // pas de réseau : lecture seule, données de la copie du téléphone
  nouvelleVersion: null,        // service worker en attente (bandeau « Nouvelle version »)
};

function donneesVides() {
  return {
    steps: [],
    createurs: [],
    lieux: [],
    membres: [],                // lignes de membres_crew
    sousCategories: [],         // ex. « Waistline technique » (gyal), « Gun moves » (new school) ; liste écrite par sql/07
    lexique: [],
    histoire: [],
    histoireCreateurs: [],      // créateurs concernés par une fiche d'histoire
    cours: [],                  // mes cours + les cours donnés où j'étais (+ pour Emma, les cours donnés des profs)
    coursSteps: [],             // steps de ces cours
    coursEleves: [],            // présences : celles de mes cours donnés, ou ma propre ligne
    coursInvites: [],           // invitées d'un cours suivi (5h) : celles de mes cours, ou ma propre ligne
    coursCreateurs: [],         // créateurs abordés dans ces cours
    notesCours: new Map(),      // cours_id → mes notes sur ce cours
    accesSteps: [],             // accès directs à un step (sql/15) : tous pour Emma et les profs, les siens pour une élève
    membresListe: [],           // { id, prenom, role } : pour cocher les présences (Emma et les profs)
    perso: new Map(),           // step_id → ligne de perso_steps (partie privée)
    modifs: new Map(),          // "table:id" → { prenom, modifie_le } (Emma et Jade seulement)
  };
}

// ---------- Libellés ----------
const ETIQUETTES = {
  man: { lettre: "M", nom: "Male" },
  gyal: { lettre: "F", nom: "Female" },
  neutre: { lettre: "N", nom: "Neutre" },
  mixte: { lettre: "X", nom: "Mixte" },
};
const EPOQUES = { old_school: "Old school", middle_school: "Middle school", new_school: "New school" };
const LIEN_VALIDE = /^https:\/\/\S+$/;

// ---------- Outils ----------

// Crée un élément. Le texte passe toujours par textContent : jamais de HTML venant des données.
function el(tag, attrs = {}, ...enfants) {
  const e = document.createElement(tag);
  for (const [cle, valeur] of Object.entries(attrs)) {
    if (valeur === undefined || valeur === null || valeur === false) continue;
    if (cle === "text") e.textContent = valeur;
    else if (cle === "class") e.className = valeur;
    else if (cle.startsWith("on") && typeof valeur === "function") e.addEventListener(cle.slice(2), valeur);
    else if (["value", "checked", "disabled", "hidden", "selected"].includes(cle)) e[cle] = valeur;
    else e.setAttribute(cle, valeur === true ? "" : String(valeur));
  }
  for (const enfant of enfants.flat()) {
    if (enfant === null || enfant === undefined || enfant === false) continue;
    e.append(enfant instanceof Node ? enfant : document.createTextNode(String(enfant)));
  }
  return e;
}

// Icône SVG à partir d'un tracé (dessins fixes, écrits dans le code)
function icone(trace, taille = 20, epaisseur = 2.2) {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("width", taille);
  svg.setAttribute("height", taille);
  svg.setAttribute("fill", "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", epaisseur);
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");
  svg.setAttribute("aria-hidden", "true");
  const p = document.createElementNS(ns, "path");
  p.setAttribute("d", trace);
  svg.append(p);
  return svg;
}

// Le dé : une face à 5 points pleins, un peu penchée (les points en trait fin ne se voyaient pas)
function iconeDe(taille = 24) {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 24 24"); svg.setAttribute("width", taille); svg.setAttribute("height", taille);
  svg.setAttribute("aria-hidden", "true");
  const g = document.createElementNS(ns, "g");
  g.setAttribute("transform", "rotate(-12 12 12)");
  const face = document.createElementNS(ns, "rect");
  for (const [k, v] of Object.entries({ x: 3, y: 3, width: 18, height: 18, rx: 4.5, fill: "none", stroke: "currentColor", "stroke-width": 2 })) face.setAttribute(k, v);
  g.append(face);
  for (const [cx, cy] of [[8, 8], [16, 8], [12, 12], [8, 16], [16, 16]]) {
    const point = document.createElementNS(ns, "circle");
    point.setAttribute("cx", cx); point.setAttribute("cy", cy); point.setAttribute("r", 1.8); point.setAttribute("fill", "currentColor");
    g.append(point);
  }
  svg.append(g);
  return svg;
}
const ICONES = {
  plus: "M12 5v14M5 12h14",
  retour: "M15 5l-7 7 7 7",
  chevron: "M9 5l7 7-7 7",
  loupe: "M11 4a7 7 0 1 0 0 14a7 7 0 1 0 0-14M20 20l-3.5-3.5",
  lien: "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1",
  cadenas: "M7 11V8a5 5 0 0 1 10 0v3M5 11h14v10H5z",
  horloge: "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18M12 7v5l3 2",
  video: "M3 7h12v10H3zM15 10.5l6-3.5v10l-6-3.5",
  steps: "M9 18V5l11-2v13M6 15a3 3 0 1 0 0 6a3 3 0 1 0 0-6M17 13a3 3 0 1 0 0 6a3 3 0 1 0 0-6",
  carte: "M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21zM12 7a2.5 2.5 0 1 0 0 5a2.5 2.5 0 1 0 0-5",
  cours: "M5 5h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2M3 10h18M8 3v4M16 3v4",
  photo: "M4 8h3l2-3h6l2 3h3v11H4zM12 9.8a3.2 3.2 0 1 0 0 6.4a3.2 3.2 0 1 0 0-6.4",
  savoir: "M4 19.5A2.5 2.5 0 0 1 6.5 17H20V3H6.5A2.5 2.5 0 0 0 4 5.5zM4 19.5A2.5 2.5 0 0 0 6.5 22H20v-5",
};

// Pastille M / G / N / X (« ? » si pas encore renseigné)
function lettre(etiquette, options = {}) {
  const info = ETIQUETTES[etiquette];
  const classes = ["lettre", info ? etiquette : "inconnu", options.carre ? "carre" : "", options.petite ? "petite" : "", options.classe || ""].join(" ");
  return el("span", { class: classes, "aria-label": info ? info.nom : "Pas encore renseigné" }, info ? info.lettre : "?");
}

// Pour chercher sans accents ni majuscules
function sansAccents(texte) {
  return (texte || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
}

// Date lisible en heure de Bruxelles
const formatDate = new Intl.DateTimeFormat("fr-BE", { timeZone: "Europe/Brussels", dateStyle: "short", timeStyle: "short" });
function dateLisible(iso) { return iso ? formatDate.format(new Date(iso)) : ""; }

// Stockage du téléphone (peut être indisponible : on ne plante jamais)
function lireLocal(cle, defaut) {
  try { const v = localStorage.getItem("dh_" + cle); return v === null ? defaut : JSON.parse(v); } catch (e) { return defaut; }
}
function ecrireLocal(cle, valeur) {
  try { localStorage.setItem("dh_" + cle, JSON.stringify(valeur)); } catch (e) { /* tant pis */ }
}

// Message court en haut de l'écran
let minuterieMessage = null;
function message(texte, erreur = false) {
  const zone = document.getElementById("message");
  const coche = erreur ? null : el("span", { class: "coche-ok", "aria-hidden": "true" }, icone("M5 12.5l4.5 4.5L19 7.5", 20, 2.6));
  zone.replaceChildren(...[coche, document.createTextNode(texte)].filter(Boolean));
  zone.className = "visible" + (erreur ? " erreur-msg" : "");
  if (erreur) secouer(zone);
  clearTimeout(minuterieMessage);
  minuterieMessage = setTimeout(() => { zone.className = ""; }, erreur ? 5000 : 2500);
}

// ---------- Mouvements (transitions.dev) ----------
// « Réduire les animations » activé sur le téléphone ?
const mouvementReduit = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;
// Rejoue une animation CSS : on retire la classe, on force le navigateur à recalculer, on la remet
function rejouer(element, classe) {
  element.classList.remove(classe);
  void element.offsetWidth;
  element.classList.add(classe);
}
function secouer(element) {
  rejouer(element, "secoue");
  setTimeout(() => element.classList.remove("secoue"), 300);
}
// Choix à une seule réponse (.segments, .tri) : une « pilule » noire glisse sous le bouton choisi.
// L'appli redessine souvent ces boutons : on garde la dernière position de chaque groupe (par son aria-label)
// pour faire partir la pilule de l'ancien bouton.
let glissementsOnglet = 0;   // compte les changements d'onglet (pour ne retirer que la classe du dernier)
const positionsPilules = new Map();
function poserPilule(pilule, p, anime) {
  if (!anime) pilule.style.transition = "none";
  pilule.style.transform = `translate(${p.x}px, ${p.y}px)`;
  pilule.style.width = p.l + "px";
  pilule.style.height = p.h + "px";
  if (!anime) { void pilule.offsetWidth; pilule.style.transition = ""; }
}
function placerPilules(sansAnimation = false) {
  for (const groupe of document.querySelectorAll(".segments, .tri")) {
    const choisis = groupe.querySelectorAll(":scope > button[aria-pressed=true]");
    let pilule = groupe.querySelector(":scope > .pilule");
    if (choisis.length !== 1 || !groupe.getClientRects().length) {   // plusieurs choix possibles, aucun, ou caché
      if (pilule) pilule.remove();
      groupe.classList.remove("a-pilule");
      continue;
    }
    const b = choisis[0];
    const cible = { x: b.offsetLeft, y: b.offsetTop, l: b.offsetWidth, h: b.offsetHeight };
    const cle = groupe.getAttribute("aria-label") || "";
    if (!pilule) {
      pilule = el("span", { class: "pilule", "aria-hidden": "true" });
      groupe.prepend(pilule);
      groupe.classList.add("a-pilule");
      poserPilule(pilule, positionsPilules.get(cle) || cible, false);
    }
    poserPilule(pilule, cible, !sansAnimation && !mouvementReduit());
    positionsPilules.set(cle, cible);
  }
}
// On surveille la page : dès que des boutons sont redessinés ou changent d'état, on replace les pilules
let pilulesEnAttente = false;
new MutationObserver(() => {
  if (pilulesEnAttente) return;
  pilulesEnAttente = true;
  requestAnimationFrame(() => { pilulesEnAttente = false; placerPilules(); });
}).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["aria-pressed", "hidden"] });
window.addEventListener("resize", () => placerPilules(true));

// ---------- Contournement d'un bug d'iOS 26 ----------
// Après la fermeture du clavier, iOS laisse parfois la zone visible décalée : la barre du bas (« fixed »)
// flotte au milieu de l'écran. Quand le clavier se ferme, on fait recalculer la position au téléphone :
// un défilement d'un pixel aller-retour, et la barre cachée puis remontrée.
function recalerApresClavier() {
  setTimeout(() => {
    const actif = document.activeElement;
    if (actif && actif.matches("input, textarea, select")) return;   // on est passé dans un autre champ : clavier encore ouvert
    const x = window.scrollX, y = window.scrollY;
    window.scrollTo(x, y + 1);
    window.scrollTo(x, y);
    const barre = document.getElementById("barre");
    if (barre) { barre.style.display = "none"; void barre.offsetHeight; barre.style.display = ""; }
  }, 350);   // le temps que le clavier finisse de descendre
}
document.addEventListener("focusout", (e) => {
  if (e.target instanceof Element && e.target.matches("input, textarea, select")) recalerApresClavier();
});

// Pas de réseau ? (Chrome : « Failed to fetch », Safari : « Load failed », Firefox : « NetworkError »)
function estErreurReseau(erreur) {
  if (!navigator.onLine) return true;
  const texte = erreur ? (erreur.name || "") + " " + (erreur.message || "") : "";
  return /Failed to fetch|Load failed|NetworkError|network|AuthRetryableFetchError/i.test(texte);
}

// Erreur Supabase → phrase compréhensible
function erreurLisible(erreur) {
  const code = erreur && erreur.code;
  if (code === "23505") return "Ce nom existe déjà.";
  if (code === "23503") return "Cette fiche est utilisée ailleurs : impossible de la supprimer.";
  if (code === "23514") return "Une des valeurs n'est pas acceptée.";
  if (code === "42501") return "Tu n'as pas le droit de faire ça.";
  if (estErreurReseau(erreur)) return "Pas de réseau : réessaie plus tard.";
  return "Erreur : " + ((erreur && erreur.message) || "inconnue");
}

// Rôles : admin (Emma), prof, eleve. « Éditrice » = admin ou prof : voit et enrichit toute la base commune.
App.estEditrice = () => !!App.profil && (App.profil.role === "admin" || App.profil.role === "prof");
App.estAdmin = () => !!App.profil && App.profil.role === "admin";
App.estEleve = () => !!App.profil && App.profil.role === "eleve";
App.estAMoi = (step) => !!step && !!step.proprietaire && step.proprietaire === App.uid;   // step privé de la personne connectée
App.prenomMembre = (id) => { const m = App.donnees.membresListe.find((x) => x.id === id); return m ? m.prenom : null; };
App.peutEcrire = () => App.estEditrice() && !App.horsLigne;   // base commune : boutons d'ajout et de modification
// Espace privé (Ma bibliothèque, cours) : chaque membre, copines comprises, a le sien (script 11)
App.aEspacePrive = () => !!App.profil;
App.peutEcrirePrive = () => App.aEspacePrive() && !App.horsLigne;
App.createur = (id) => App.donnees.createurs.find((c) => c.id === id) || null;
App.sousCategorie = (cle) => App.donnees.sousCategories.find((x) => x.cle === cle) || null;
App.lieu = (id) => App.donnees.lieux.find((l) => l.id === id) || null;
// « Trench Town, Kingston » pour un quartier, « Kingston » pour une ville
App.nomLieu = function (id) {
  const l = App.lieu(id);
  if (!l) return "";
  const ville = l.ville_id ? App.lieu(l.ville_id) : null;
  return ville ? l.nom + ", " + ville.nom : l.nom;
};
App.modif = (table, id) => App.donnees.modifs.get(table + ":" + id) || null;

// ---------- Feuilles plein écran ----------
// Si `redessinable` est vrai, la feuille est redessinée après chaque enregistrement (fiches, pas formulaires)
App.ouvrirFeuille = function (construire, redessinable = false) {
  const feuille = el("div", { class: "feuille entre", role: "dialog", "aria-modal": "true" });
  const contenu = el("div", { class: "feuille-contenu" });
  feuille.append(contenu);
  document.getElementById("feuilles").append(feuille);
  App.feuilles.push(feuille);
  document.body.style.overflow = "hidden";
  if (redessinable) feuille.redessiner = () => construire(contenu);
  construire(contenu);
  App.verifierRetour();
  return feuille;
};
// Feuille qui monte du bas (dé) : toucher le fond sombre la ferme
App.ouvrirTiroir = function (construire) {
  const f = App.ouvrirFeuille(construire);
  f.classList.add("tiroir");
  f.addEventListener("click", (e) => { if (e.target === f) App.fermerFeuille(); });
  return f;
};
// Après un enregistrement : redessine l'onglet et les fiches ouvertes (les formulaires restent tels quels)
App.rafraichir = function () {
  for (const f of App.feuilles) if (f.redessiner) f.redessiner();
  App.redessiner();
};
App.fermerFeuille = function () {
  const f = App.feuilles.pop();
  if (f) retirerFeuille(f);
  if (!App.feuilles.length) document.body.style.overflow = "";
  App.verifierRetour();
};

// La fiche fermée repart en glissant, puis disparaît (tout de suite si « Réduire les animations »)
function retirerFeuille(f) {
  if (mouvementReduit()) { f.remove(); return; }
  f.classList.remove("entre");
  f.classList.add("sort");
  f.addEventListener("animationend", (e) => { if (e.target === f) f.remove(); });
  setTimeout(() => f.remove(), 600);   // filet de sécurité
}

// ---------- Bouton retour d'Android (et geste retour) ----------
// Tant qu'une fiche, un tiroir ou le panneau d'un lieu est ouvert, l'appli garde UNE page en plus dans l'historique.
// Le retour la consomme : on ferme alors ce qui est au-dessus, et on remet la page s'il reste quelque chose d'ouvert.
// Rien d'ouvert : le retour quitte l'appli, comme une appli normale.
const etatRetour = { arme: false, ignorer: false };
App.panneauOuvert = null;   // le panneau d'un lieu (carte), s'il est affiché
function quelqueChoseOuvert() {
  const p = App.panneauOuvert;
  return App.feuilles.length > 0 || (!!p && p.isConnected && !p.hidden);
}
App.verifierRetour = function () {
  if (quelqueChoseOuvert() && !etatRetour.arme) {
    history.pushState({ riddim: "fiche" }, "");
    etatRetour.arme = true;
  } else if (!quelqueChoseOuvert() && etatRetour.arme) {
    // Fermé par un bouton : on retire la page en plus, un peu après (une autre fiche peut s'ouvrir juste après)
    setTimeout(() => {
      if (quelqueChoseOuvert() || !etatRetour.arme) return;
      etatRetour.arme = false; etatRetour.ignorer = true;
      history.back();
    }, 0);
  }
};
window.addEventListener("popstate", () => {
  if (etatRetour.ignorer) { etatRetour.ignorer = false; return; }   // c'est nous qui avons reculé
  if (!etatRetour.arme) return;
  etatRetour.arme = false;
  if (App.feuilles.length) App.fermerFeuille();             // remet la page s'il reste une fiche
  else if (App.panneauOuvert) { App.panneauOuvert.hidden = true; App.panneauOuvert = null; }
});
// Appli rechargée avec une fiche ouverte : la page en plus ne sert plus
if (history.state && history.state.riddim) history.replaceState(null, "");
App.fermerToutesLesFeuilles = function () {
  while (App.feuilles.length) App.fermerFeuille();
};
App.boutonRetour = function (texte, quandOnTouche) {
  return el("button", { type: "button", class: "bouton-retour", onclick: quandOnTouche || App.fermerFeuille },
    icone(ICONES.retour, 20, 2.4), texte);
};

// ---------- Lecture des données ----------

// Colonnes de la partie privée d'un step (perso_steps)
const COLONNES_PERSO = "step_id, notes, dans_biblio, reperes, video";   // (niveau et « à travailler » : plus affichés depuis la 5e)

// Lit toute une table, par paquets de 1000 (limite de l'API)
async function toutLire(table, colonnes, tri) {
  const lignes = [];
  for (let debut = 0; ; debut += 1000) {
    let requete = App.client.from(table).select(colonnes).range(debut, debut + 999);
    if (tri) requete = requete.order(tri);
    const { data, error } = await requete;
    if (error) throw error;
    lignes.push(...data);
    if (data.length < 1000) return lignes;
  }
}

App.chargerTout = async function () {
  const [steps, createurs, lieux, membres, lexique, histoire, histoireCreateurs, sousCategories] = await Promise.all([
    toutLire("steps", "*", "id"),
    toutLire("createurs", "*", "id"),
    toutLire("lieux", "id, type, nom, ville_id, latitude, longitude, modifie_le", "id"),
    toutLire("membres_crew", "crew_id, personne_id, fondateur, ancien"),
    toutLire("lexique", "id, terme, definition, exemple, lien, modifie_le", "id"),
    toutLire("histoire", "id, titre, epoques, texte, liens, modifie_le", "id"),
    toutLire("histoire_createurs", "histoire_id, createur_id"),
    toutLire("sous_categories", "cle, etiquette, epoque, nom, ordre", "ordre"),
  ]);
  App.donnees.sousCategories = sousCategories;
  App.donnees.lexique = lexique;
  App.donnees.histoire = histoire;
  App.donnees.histoireCreateurs = histoireCreateurs;
  App.donnees.steps = steps;
  App.donnees.createurs = createurs;
  App.donnees.lieux = lieux;
  App.donnees.membres = membres;
  // Espace privé de la personne connectée (la base ne renvoie que ses lignes)
  const [perso, cours, coursSteps, coursEleves, coursInvites, coursCreateurs, notesCours, accesSteps, modifs, membresListe] = await Promise.all([
    toutLire("perso_steps", COLONNES_PERSO),
    toutLire("cours", "id, personne, type, titre, programme, jour, prof_texte, prof_createur_id, salle, lien_chore, proposee_a, proposition_refusee, modifie_le", "id"),
    toutLire("cours_steps", "id, cours_id, step_id, nom_step", "id"),
    toutLire("cours_eleves", "cours_id, eleve"),
    toutLire("cours_invites", "cours_id, personne, prenom_invitant"),
    toutLire("cours_createurs", "cours_id, createur_id"),
    toutLire("notes_cours", "cours_id, notes, modifie_le"),
    toutLire("acces_steps", "step_id, eleve, donne_par, prenom_donneur, donne_le"),
    App.estEditrice() ? toutLire("modifications", "table_nom, fiche_id, prenom, modifie_le") : [],   // « modifié par » : Emma et les profs
    App.estEditrice() ? App.client.rpc("liste_membres").then(({ data, error }) => { if (error) throw error; return data || []; }) : [],
  ]);
  App.donnees.cours = cours;
  App.donnees.coursSteps = coursSteps;
  App.donnees.coursEleves = coursEleves;
  App.donnees.coursInvites = coursInvites;
  App.donnees.coursCreateurs = coursCreateurs;
  App.donnees.notesCours = new Map(notesCours.map((n) => [n.cours_id, n]));
  App.donnees.membresListe = membresListe;
  App.donnees.accesSteps = accesSteps;
  App.donnees.perso = new Map(perso.map((p) => [p.step_id, p]));
  App.donnees.modifs = new Map(modifs.map((m) => [m.table_nom + ":" + m.fiche_id, m]));
  App.derniereLecture = Date.now();
  App.sauverCopie();
  await App.chargerPhotos();
};

// ---------- Copie des données sur le téléphone (lecture hors connexion) ----------
// Effacée à la déconnexion. Les photos n'y sont pas (liens signés).
const CLE_COPIE = "copie";
App.sauverCopie = function () {
  const d = App.donnees;
  ecrireLocal(CLE_COPIE, { version: 2, le: new Date().toISOString(), profil: App.profil, email: App.email, uid: App.uid,
    donnees: { ...d, perso: [...d.perso.values()], modifs: [...d.modifs.values()], notesCours: [...d.notesCours.values()] } });
};
App.lireCopie = function () {
  const c = lireLocal(CLE_COPIE, null);
  return c && c.version === 2 && c.profil && c.donnees ? c : null;   // version 1 (avant 5a) : ignorée
};
// Nom court de l'appareil, pour la liste d'Emma (« iPhone », « Android », « Ordinateur »)
function nomAppareil() {
  const ua = navigator.userAgent;
  const type = /iPhone|iPod/.test(ua) ? "iPhone" : /iPad/.test(ua) ? "iPad" : /Android/.test(ua) ? "Android" : "Ordinateur";
  const installee = window.matchMedia && window.matchMedia("(display-mode: standalone)").matches;
  return type + (installee ? " (appli)" : " (navigateur)");
}
function effacerCopie() {
  try { localStorage.removeItem("dh_" + CLE_COPIE); } catch (e) { /* tant pis */ }
}

// ---------- Photos (dossier fermé : liens signés) ----------
// Une photo est retrouvée par son chemin ET la date de modification de la fiche :
// une photo remplacée change la date, donc un nouveau lien, et le téléphone ne ressort pas l'ancienne.
const DUREE_LIEN = 3600;   // secondes
App.chargerPhotos = async function () {
  const gardes = new Map();
  const aSigner = new Map();   // chemin → clé
  for (const c of App.donnees.createurs) {
    if (!c.photo_chemin) continue;
    const cle = c.photo_chemin + "|" + c.modifie_le;
    const connu = App.photos.get(cle);
    if (connu && connu.expire - Date.now() > 10 * 60 * 1000) gardes.set(cle, connu);   // encore valable 10 min au moins
    else aSigner.set(c.photo_chemin, cle);
  }
  if (aSigner.size) {
    try {
      const { data, error } = await App.client.storage.from("photos").createSignedUrls([...aSigner.keys()], DUREE_LIEN);
      if (error) throw error;
      for (const d of data) {
        if (d.signedUrl && aSigner.has(d.path)) gardes.set(aSigner.get(d.path), { url: d.signedUrl, expire: Date.now() + DUREE_LIEN * 1000 });
      }
    } catch (e) { /* pas de réseau : les silhouettes s'affichent */ }
  }
  App.photos = gardes;
};
App.urlPhoto = function (c) {
  if (!c || !c.photo_chemin) return null;
  const p = App.photos.get(c.photo_chemin + "|" + c.modifie_le);
  return p ? p.url : null;
};

// ---------- Écriture avec le contrôle « modifiée entre-temps » ----------
// Renvoie { ligne } si c'est enregistré, { conflit: true } si la fiche a changé depuis son ouverture.
App.modifierFiche = async function (table, id, valeurs, dateOuverture) {
  const { data, error } = await App.client.from(table).update(valeurs)
    .eq("id", id).eq("modifie_le", dateOuverture).select();
  if (error) throw error;
  if (!data.length) return { conflit: true };
  return { ligne: data[0] };
};

// ---------- Onglets ----------
App.enregistrerOnglet = function (id, onglet) {
  App.onglets[id] = onglet;
  if (!App.ordreOnglets.includes(id)) App.ordreOnglets.push(id);
};

App.dessinerBarre = function () {
  const barre = document.getElementById("barre");
  barre.replaceChildren();
  for (const id of App.ordreOnglets) {
    const onglet = App.onglets[id];
    if (onglet.visible && !onglet.visible()) continue;
    barre.append(el("button", {
      type: "button",
      "aria-current": id === App.ongletActif ? "page" : null,
      onclick: () => {
        const avant = App.ordreOnglets.indexOf(App.ongletActif), apres = App.ordreOnglets.indexOf(id);
        App.ongletActif = id; ecrireLocal("onglet", id); App.dessinerBarre(); App.redessiner(); window.scrollTo(0, 0);
        const contenu = document.getElementById("contenu");
        contenu.classList.remove("entre-droite", "entre-gauche");
        if (apres !== avant) {
          rejouer(contenu, apres > avant ? "entre-droite" : "entre-gauche");
          // le glissement fini, on retire la classe (et donc la coupure de ce qui dépasse)
          const numero = ++glissementsOnglet;
          setTimeout(() => { if (numero === glissementsOnglet) contenu.classList.remove("entre-droite", "entre-gauche"); }, 500);
        }
      },
    }, icone(onglet.icone, 24, id === App.ongletActif ? 2.2 : 2), onglet.titre));
  }
};

App.redessiner = function () {
  if (App.quandOnQuitte) { App.quandOnQuitte(); App.quandOnQuitte = null; }   // ex. la carte se démonte
  const contenu = document.getElementById("contenu");
  contenu.replaceChildren();
  document.querySelectorAll(".bouton-hasard").forEach((b) => b.remove());
  const onglet = App.onglets[App.ongletActif];
  if (onglet) onglet.dessiner(contenu);
  App.verifierRetour();   // ex. le panneau d'un lieu a disparu avec la carte
};

// En-tête d'un onglet : grand titre en lettres d'affiche + bouton du profil (déconnexion)
// titre : un texte, ou { titre, surtitre, sous (élément sous le titre), grand }
App.entete = function (titre, ...actions) {
  const t = typeof titre === "string" ? { titre } : titre;
  return el("div", { class: "entete" + (t.grand ? " grand" : "") },
    el("div", { class: "entete-titre" },
      t.surtitre ? el("span", { class: "surtitre", text: t.surtitre }) : null,
      el("h1", { text: t.titre }),
      t.sous || null),
    el("div", { class: "entete-actions" }, ...actions,
      el("button", { type: "button", class: "pastille-profil", onclick: App.menuProfil, "aria-label": "Profil et déconnexion" },
        App.profil ? App.profil.prenom : "")));
};

// Décors derrière le haut d'un onglet : dessins fixes écrits ici (jamais de données dedans)
const DECORS = {
  // Steps : bandes vert-or-noir en diagonale dans le coin
  bandes: '<svg viewBox="0 0 390 190" width="390" height="190"><g transform="translate(300 -40) rotate(35)">' +
    '<rect width="16" height="190" fill="#2F7A4D"/><rect x="22" width="16" height="190" fill="#E2B84A"/><rect x="44" width="16" height="190" fill="#1E1E1C"/></g></svg>',
  // Savoir : le drapeau en filigrane (triangles verts, X doré)
  drapeau: '<svg viewBox="0 0 390 230" preserveAspectRatio="none" width="100%" height="230">' +
    '<path d="M0 0H390L195 115Z" fill="#2F7A4D" opacity="0.12"/><path d="M0 230H390L195 115Z" fill="#2F7A4D" opacity="0.12"/>' +
    '<path d="M0 0L390 230M390 0L0 230" stroke="#E2B84A" stroke-width="30" opacity="0.4"/></svg>',
};
App.decor = function (nom) {
  const d = el("div", { class: "decor " + nom, "aria-hidden": "true" });
  d.innerHTML = DECORS[nom];
  return d;
};

// Petite bande vert-or-noir
function tricolore() {
  return el("span", { class: "tricolore", "aria-hidden": "true" }, el("span"), el("span"), el("span"));
}

App.menuProfil = function () {
  App.ouvrirFeuille((c) => {
    const roles = { admin: "Tout (ajouter, modifier, supprimer)", prof: "Prof : toute la base, ajouter et modifier, donner des cours",
      eleve: "Élève : les steps de tes cours, et tes steps à toi" };
    c.append(
      el("div", { class: "feuille-haut" }, App.boutonRetour("Retour")),
      el("h1", { text: App.profil.prenom }),
      el("div", { class: "bloc" },
        el("h2", { text: "Compte connecté" }), el("p", { text: App.email || "?" }),
        el("h2", { text: "Mes droits" }), el("p", { text: roles[App.profil.role] || App.profil.role }),
        App.horsLigne ? el("h2", { text: "Hors connexion" }) : null,
        App.horsLigne ? el("p", { text: "Données du " + dateLisible((App.lireCopie() || {}).le) + ", en lecture seule." }) : null),
      el("div", { class: "ligne-boutons" }, el("button", { type: "button", class: "bouton-secondaire", onclick: App.ouvrirAide }, "Comment ça marche")),
      el("button", { type: "button", class: "bouton-danger", onclick: App.deconnecter }, "Se déconnecter de ce téléphone"),
    );
  });
};

// ---------- Aide : « Comment ça marche », selon le rôle ----------
const AIDE_COMMUNE = [
  ["Ma bibliothèque", "Tes repères, tes notes et ta vidéo, dans la fiche de chaque step. Personne d'autre ne les voit."],
  ["Le dé", "Le bouton rond en bas à droite (onglet Steps) tire des steps au hasard : choisis combien, parmi quels steps et quelles étiquettes."],
  ["Hors connexion", "Sans réseau, tu lis la dernière copie gardée sur le téléphone, sans rien modifier. Un bandeau « Hors connexion · lecture seule » le rappelle ; tout revient avec le réseau."],
  ["Nouvelle version", "Quand le bandeau « Nouvelle version disponible » apparaît en bas, touche « Recharger »."],
];
const AIDE = {
  eleve: [
    ["Tes steps", "« Ma bibliothèque » contient les steps des cours où ta prof t'a cochée, ceux qu'une prof t'a partagés (« Partagé par… ») et les steps que tu as toi-même ajoutés (« Privé »)."],
    ["Ajouter un step", "Le + crée un step dans ta bibliothèque : personne d'autre ne le voit, profs comprises."],
    ["Tes cours", "Onglet Cours : les cours où tu étais (« Tu étais là »), ceux où on t'a invitée (« Invitée par… », tu peux les retirer) et tes cours à toi. Tes notes sur un cours sont pour toi seule."],
    ...AIDE_COMMUNE,
    ["Tes appareils", "2 au maximum (Safari et l'appli installée comptent pour deux). Installe l'appli depuis Safari (Partager → Sur l'écran d'accueil) et connecte-toi dans l'appli. Pour changer de téléphone, déconnecte-toi d'abord de l'ancien."],
  ],
  prof: [
    ["La base commune", "Steps → « Commune » : toute la base. Le + ajoute un step, un step à toi (privé), une personne ou un crew (avec ses steps)."],
    ["Donner un cours", "Cours → + → « Cours donné » : coche les élèves présentes, les steps partagés et les créateurs abordés. Elles les voient tout de suite. Décocher une élève lui retire l'accès."],
    ["Donner accès sans cours", "Fiche d'un step → « Donner accès » : coche des élèves. Tu ne retires que les accès que tu as donnés."],
    ["Inviter à un cours suivi", "Dans un cours suivi (stage, cours d'une autre prof…), « Avec qui ? » : coche qui y était aussi. Elles le voient dans leurs cours suivis, avec leurs notes à elles ; ça ne leur ouvre pas de nouveaux steps."],
    ["Cours à valider", "Quand Emma note un cours que tu as donné, il arrive dans Cours → Cours donnés → « À valider ». « Valider » l'ajoute à tes cours donnés ; « Pas mon cours » le laisse à Emma."],
    ["Ce que tu ne fais pas", "Supprimer une fiche (step, créateur, lieu…) : demande à Emma. Tu ne vois pas les cours des autres profs."],
    ...AIDE_COMMUNE,
    ["Tes appareils", "3 au maximum. Pour changer de téléphone, déconnecte-toi d'abord de l'ancien."],
  ],
  admin: [
    ["Tout comme une prof", "Base commune, cours donnés, « Donner accès », steps à toi."],
    ["En plus", "Supprimer les fiches, voir et gérer les cours donnés de toutes les profs, retirer n'importe quel accès."],
    ["Encoder les cours d'une prof", "Note un cours suivi avec son prénom comme prof : il lui est envoyé (« En attente de… »). Quand elle le valide, il devient son cours donné et tu y es cochée présente."],
    ["Comptes et appareils", "Nouvelle personne, rôle, appareil à libérer, sauvegarde du mois : tout est expliqué dans le README (Supabase → SQL Editor)."],
    ...AIDE_COMMUNE,
  ],
};
App.ouvrirAide = function () {
  App.ouvrirFeuille((c) => {
    const role = App.profil ? App.profil.role : "eleve";
    const titres = { eleve: "Tu es élève", prof: "Tu es prof", admin: "Tu es admin" };
    c.append(
      el("div", { class: "feuille-haut" }, App.boutonRetour("Retour")),
      el("h1", { text: "Comment ça marche" }),
      el("p", { class: "sous-titre", text: titres[role] || "" }),
      el("div", { class: "aide-liste" }, (AIDE[role] || AIDE.eleve).map(([titre, texte]) =>
        el("div", { class: "bloc" }, el("h2", { text: titre }), el("p", { text: texte })))));
  });
};

// Onglets (dans l'ordre de la barre) ; chaque fichier remplace le sien
App.enregistrerOnglet("steps", { titre: "Steps", icone: ICONES.steps, dessiner: () => {} });   // remplacé par steps.js
App.enregistrerOnglet("carte", { titre: "Carte", icone: ICONES.carte, dessiner: () => {} });   // remplacé par carte.js
App.enregistrerOnglet("cours", { titre: "Cours", icone: ICONES.cours, visible: () => App.aEspacePrive(), dessiner: () => {} });   // remplacé par cours.js
App.enregistrerOnglet("savoir", { titre: "Savoir", icone: ICONES.savoir, dessiner: () => {} });   // remplacé par savoir.js

// ---------- Connexion ----------
function montrer(ecran) {
  for (const id of ["ecran-connexion", "ecran-sans-acces", "ecran-appareils", "appli"]) document.getElementById(id).hidden = id !== ecran;
}

App.entrer = async function () {
  const { data, error } = await App.client.rpc("mon_profil");
  if (error) {
    if (estErreurReseau(error) && App.lireCopie()) { App.entrerHorsLigne(); return; }
    message(erreurLisible(error), true); montrer("ecran-connexion"); return;
  }
  App.profil = data && data[0] ? data[0] : null;
  if (!App.profil) { effacerCopie(); montrer("ecran-sans-acces"); return; }
  const { data: s } = await App.client.auth.getSession();
  App.email = s && s.session && s.session.user ? s.session.user.email || "" : "";
  App.uid = s && s.session && s.session.user ? s.session.user.id : null;
  // Limite d'appareils (sql/14) : cet appareil doit être enregistré, sinon la base ne montre rien
  const { data: appareil, error: errAppareil } = await App.client.rpc("enregistrer_appareil", { nom_appareil: nomAppareil() });
  if (errAppareil) {
    if (estErreurReseau(errAppareil) && App.lireCopie()) { App.entrerHorsLigne(); return; }
    message(erreurLisible(errAppareil), true); montrer("ecran-connexion"); return;
  }
  if (appareil === "plein") { effacerCopie(); montrer("ecran-appareils"); return; }
  try {
    await App.chargerTout();
    App.changerHorsLigne(false);
  } catch (e) {
    if (estErreurReseau(e) && App.lireCopie()) { App.entrerHorsLigne(); return; }
    message(erreurLisible(e), true);
  }
  const memorise = lireLocal("onglet", "steps");
  App.ongletActif = App.onglets[memorise] && (!App.onglets[memorise].visible || App.onglets[memorise].visible()) ? memorise : "steps";
  montrer("appli");
  App.dessinerBarre();
  App.redessiner();
};

// Démarrage sans réseau : la copie du téléphone, en lecture seule
App.entrerHorsLigne = function () {
  const c = App.lireCopie();
  App.profil = c.profil;
  App.email = c.email || "";
  App.uid = c.uid || null;
  App.donnees = { ...donneesVides(), ...c.donnees,
    perso: new Map((c.donnees.perso || []).map((p) => [p.step_id, p])),
    modifs: new Map((c.donnees.modifs || []).map((m) => [m.table_nom + ":" + m.fiche_id, m])),
    notesCours: new Map((c.donnees.notesCours || []).map((n) => [n.cours_id, n])) };
  App.photos = new Map();
  App.changerHorsLigne(true);
  const memorise = lireLocal("onglet", "steps");
  App.ongletActif = App.onglets[memorise] && (!App.onglets[memorise].visible || App.onglets[memorise].visible()) ? memorise : "steps";
  montrer("appli");
  App.dessinerBarre();
  App.redessiner();
};

App.changerHorsLigne = function (horsLigne) {
  App.horsLigne = horsLigne;
  document.body.classList.toggle("hors-ligne", horsLigne);
  App.majBandeau();
};

// Le réseau revient : on se reconnecte (la session se renouvelle) et on recharge tout
App.reconnecter = async function () {
  if (!App.horsLigne || !navigator.onLine) return;
  const { data } = await App.client.auth.getSession();
  if (!data.session) return;   // session pas encore renouvelée : on réessaiera
  App.fermerToutesLesFeuilles();
  await App.entrer();
  if (!App.horsLigne) message("Connexion retrouvée");
};

// ---------- Bandeau en bas : hors connexion, ou nouvelle version ----------
App.majBandeau = function () {
  const b = document.getElementById("bandeau");
  b.replaceChildren();
  if (App.nouvelleVersion) {
    b.className = "version";
    b.append(el("span", { text: "Nouvelle version disponible" }),
      el("button", { type: "button", onclick: () => { App.rechargementDemande = true; App.nouvelleVersion.postMessage("activer"); } }, "Recharger"));
  } else if (App.horsLigne && App.profil) {
    b.className = "";
    b.append(el("span", { text: "Hors connexion · lecture seule" }));
  }
  b.hidden = !b.childNodes.length;
  document.body.classList.toggle("avec-bandeau", !b.hidden);
};

// ---------- Service worker : appli gardée sur le téléphone, mises à jour ----------
App.enregistrerServiceWorker = async function () {
  if (!("serviceWorker" in navigator)) return;
  try {
    const reg = await navigator.serviceWorker.register("sw.js");
    const proposer = (sw) => { App.nouvelleVersion = sw; App.majBandeau(); };
    if (reg.waiting && navigator.serviceWorker.controller) proposer(reg.waiting);
    reg.addEventListener("updatefound", () => {
      const sw = reg.installing;
      if (sw) sw.addEventListener("statechange", () => { if (sw.state === "installed" && navigator.serviceWorker.controller) proposer(sw); });
    });
    // On recharge seulement quand on l'a demandé (pas à la toute première installation)
    navigator.serviceWorker.addEventListener("controllerchange", () => { if (App.rechargementDemande) location.reload(); });
    App.verifierVersion = () => reg.update().catch(() => { /* hors connexion */ });
  } catch (e) { /* pas de service worker : l'appli marche quand même, en ligne */ }
  // Demande à l'iPhone de ne pas effacer les données de l'appli (accordé pour une appli de l'écran d'accueil)
  try { if (navigator.storage && navigator.storage.persist) await navigator.storage.persist(); } catch (e) { /* tant pis */ }
};

App.deconnecter = async function () {
  App.fermerToutesLesFeuilles();
  effacerCopie();
  try { await App.client.rpc("liberer_appareil"); } catch (e) { /* hors connexion : la place se libère quand Supabase oublie la session */ }
  await App.client.auth.signOut({ scope: "local" });   // ce téléphone seulement
  if (App.quandOnQuitte) { App.quandOnQuitte(); App.quandOnQuitte = null; }
  document.getElementById("contenu").replaceChildren();
  App.profil = null;
  App.email = "";
  App.uid = null;
  App.donnees = donneesVides();
  App.photos = new Map();
  App.changerHorsLigne(false);
  montrer("ecran-connexion");
};

// Mauvais e-mail ou mot de passe : les champs secouent et passent en rouge 3 secondes
function erreurConnexion() {
  for (const champ of document.querySelectorAll("#form-connexion input")) {
    champ.classList.add("en-erreur");
    secouer(champ);
    clearTimeout(champ.minuterie);
    champ.minuterie = setTimeout(() => champ.classList.remove("en-erreur"), 3300);
  }
}

App.demarrer = async function () {
  if (!window.supabase || typeof CONFIG === "undefined") {   // CONFIG est une constante, pas une propriété de window
    document.body.textContent = "Impossible de charger l'appli (fichier manquant ou bloqué).";
    return;
  }
  App.client = supabase.createClient(CONFIG.SUPABASE_URL, CONFIG.SUPABASE_CLE_PUBLIQUE);

  document.getElementById("form-connexion").addEventListener("submit", async (e) => {
    e.preventDefault();
    const bouton = document.getElementById("bouton-connexion");
    const zoneErreur = document.getElementById("connexion-erreur");
    zoneErreur.textContent = "";
    const email = document.getElementById("connexion-email").value.trim();
    const mdp = document.getElementById("connexion-mdp").value;
    if (!email || !mdp) { zoneErreur.textContent = "Remplis l'e-mail et le mot de passe."; erreurConnexion(); return; }
    bouton.disabled = true;
    const { error } = await App.client.auth.signInWithPassword({ email, password: mdp });
    bouton.disabled = false;
    if (error) {
      zoneErreur.textContent = /invalid/i.test(error.message) ? "E-mail ou mot de passe incorrect." : erreurLisible(error);
      erreurConnexion();
      return;
    }
    document.getElementById("connexion-mdp").value = "";
    await App.entrer();
  });
  document.getElementById("bouton-deconnexion-sans-acces").addEventListener("click", App.deconnecter);
  document.getElementById("bouton-deconnexion-appareils").addEventListener("click", App.deconnecter);

  // En revenant sur l'appli après un moment, on relit les données (Jade a pu modifier entre-temps)
  document.addEventListener("visibilitychange", async () => {
    if (document.visibilityState !== "visible") return;
    if (App.verifierVersion) App.verifierVersion();
    if (!App.profil) return;
    if (App.horsLigne) { App.reconnecter(); return; }
    if (Date.now() - App.derniereLecture < 60 * 1000) return;
    try { await App.chargerTout(); if (!App.feuilles.length) App.redessiner(); } catch (e) { /* hors connexion : on garde ce qu'on a */ }
    // (si une fiche est ouverte, on ne la redessine pas sous les doigts : elle le sera au prochain enregistrement)
  });

  // Réseau perdu / retrouvé
  window.addEventListener("offline", () => { if (App.profil && !App.horsLigne) { App.changerHorsLigne(true); App.rafraichir(); } });
  window.addEventListener("online", () => { App.reconnecter(); });

  App.enregistrerServiceWorker();

  const { data, error } = await App.client.auth.getSession();
  if (data.session) await App.entrer();
  else if ((!navigator.onLine || estErreurReseau(error)) && App.lireCopie()) App.entrerHorsLigne();   // session à renouveler, pas de réseau
  else montrer("ecran-connexion");
};

document.addEventListener("DOMContentLoaded", App.demarrer);
