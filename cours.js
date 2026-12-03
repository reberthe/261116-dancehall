// cours.js — onglet Cours : liste par mois, fiche, formulaire.
// Deux sortes de cours : « perso » (mon journal, pour moi seule) et « donné » (par une prof : élèves présentes, steps partagés,
// créateurs abordés ; les présentes voient ses steps). Mes notes sur un cours sont toujours pour moi seule (table notes_cours).
"use strict";

let rechercheCours = "";

// ---------- Dates (un cours a un jour, sans heure) ----------
const formatJourCourt = new Intl.DateTimeFormat("fr-BE", { timeZone: "UTC", weekday: "short", day: "numeric", month: "short" });
const formatJourLong = new Intl.DateTimeFormat("fr-BE", { timeZone: "UTC", weekday: "long", day: "numeric", month: "long", year: "numeric" });
const formatMois = new Intl.DateTimeFormat("fr-BE", { timeZone: "UTC", month: "long", year: "numeric" });
const formatJourSemaine = new Intl.DateTimeFormat("fr-BE", { timeZone: "UTC", weekday: "short" });
const formatMoisCourt = new Intl.DateTimeFormat("fr-BE", { timeZone: "UTC", month: "short" });
const formatJourMois = new Intl.DateTimeFormat("fr-BE", { timeZone: "UTC", day: "numeric", month: "short" });
const formatAujourdhui = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Brussels" });   // AAAA-MM-JJ

const versDate = (jour) => new Date(jour + "T12:00:00Z");   // midi UTC : jamais de décalage d'un jour
const majuscule = (t) => t.charAt(0).toUpperCase() + t.slice(1);
function aujourdhui() { return formatAujourdhui.format(new Date()); }
function jourCourt(jour) { return formatJourCourt.format(versDate(jour)); }
function jourMois(jour) { return formatJourMois.format(versDate(jour)); }   // « 12 nov. »
function jourLong(jour) { return majuscule(formatJourLong.format(versDate(jour))); }

// ---------- Données ----------
function stepsDuCours(coursId) {
  return App.donnees.coursSteps
    .filter((cs) => cs.cours_id === coursId)
    .map((cs) => {
      const s = cs.step_id ? App.donnees.steps.find((x) => x.id === cs.step_id) : null;
      return { ...cs, step: s, nom: s ? s.nom : cs.nom_step };
    })
    .sort((a, b) => a.nom.localeCompare(b.nom, "fr"));
}
const elevesDuCours = (coursId) => App.donnees.coursEleves.filter((ce) => ce.cours_id === coursId).map((ce) => ce.eleve);
// Invitées d'un cours suivi (5h) : Emma ou une prof invite qui elle veut ; l'invitée le voit dans ses cours suivis
const invitesDuCours = (coursId) => App.donnees.coursInvites.filter((ci) => ci.cours_id === coursId).map((ci) => ci.personne);
const estInvitee = (c) => !estDonne(c) && c.personne !== App.uid && App.donnees.coursInvites.some((ci) => ci.cours_id === c.id && ci.personne === App.uid);
const invitePar = (c) => (App.donnees.coursInvites.find((ci) => ci.cours_id === c.id && ci.personne === App.uid) || {}).prenom_invitant || "?";
const createursDuCours = (coursId) => App.donnees.coursCreateurs.filter((cc) => cc.cours_id === coursId)
  .map((cc) => App.createur(cc.createur_id)).filter(Boolean).sort(parNom);
const notesDuCours = (coursId) => (App.donnees.notesCours.get(coursId) || {}).notes || "";

// Un cours donné porte le prénom de la prof (rempli par la base) ; un cours perso, le prof tapé ou relié à une fiche
function nomProf(c) {
  if (c.type === "donne") return c.prof_texte || "";
  const cr = c.prof_createur_id ? App.createur(c.prof_createur_id) : null;
  return cr ? cr.nom : c.prof_texte || "";
}
const estDonne = (c) => c.type === "donne";
const estAMoiCours = (c) => c.personne === App.uid;
const coursModifiable = (c) => App.peutEcrirePrive() && (estAMoiCours(c) || (estDonne(c) && App.estAdmin()));
// Ce qu'on écrit en haut du ticket et de la fiche
function etiquetteCours(c) {
  if (!estDonne(c)) return App.estEditrice() ? "Cours suivi" : "Cours perso";
  if (estAMoiCours(c)) return "Ton cours";
  return "Cours de " + (c.prof_texte || "?");
}

// Programme · prof, sur une ligne (ticket et fiche) : « DCS · Jade », « E&P · Ton cours », « DCS · Cours de Jade »
function enTeteCours(c) {
  return [c.programme, estDonne(c) ? etiquetteCours(c) : nomProf(c)].filter(Boolean).join(" · ");
}

// Les morceaux du grand texte : le programme et la prof séparés (pour les colorer à part)
function morceauxGrand(c) {
  const prof = estDonne(c) ? (estAMoiCours(c) ? "" : c.prof_texte) : nomProf(c);
  return [c.programme ? el("span", { class: "t-prog", text: c.programme }) : null,
    c.programme && prof ? el("span", { class: "t-sep", text: " · " }) : null,
    prof ? el("span", { class: "t-nom", text: prof }) : null].filter(Boolean);
}

// En grand sur le ticket : programme · prof (la prof d'un cours donné, sauf si c'est moi)
function enGrandCours(c) {
  const prof = estDonne(c) ? (estAMoiCours(c) ? "" : c.prof_texte) : nomProf(c);
  return [c.programme, prof].filter(Boolean).join(" · ");
}

// Créateur dont le nom est exactement celui tapé (sans accents ni majuscules)
function createurParNom(texte) {
  const cle = sansAccents(texte.trim());
  return cle ? App.donnees.createurs.find((c) => sansAccents(c.nom) === cle) || null : null;
}

// Emma et les profs : deux rubriques. « Cours donnés » (les siens ; pour Emma, aussi ceux des profs)
// et « Cours suivis » (ses cours perso : stages, cours d'autres profs…)
const cleRubriqueCours = () => "rubrique_cours:" + empreinte(App.email || "");
const rubriqueCours = () => (App.estEditrice() ? (lireLocal(cleRubriqueCours(), "donnes") === "suivis" ? "suivis" : "donnes") : null);
// Un cours donné où j'étais présente (cours d'une autre prof) compte comme un cours suivi
const jEtaisLa = (c) => estDonne(c) && !estAMoiCours(c) && App.donnees.coursEleves.some((ce) => ce.cours_id === c.id && ce.eleve === App.uid);
// Un cours suivi d'Emma qu'une prof doit valider (5g) : il n'est que dans le bloc « À valider » de cette prof
const aValiderParMoi = (c) => c.proposee_a === App.uid && c.personne !== App.uid;
const dansRubrique = (c, rubrique) => !aValiderParMoi(c) && (!rubrique || (rubrique === "donnes") === (estDonne(c) && !jEtaisLa(c)));

// Prof de l'appli dont le prénom est le nom tapé (sans accents ni majuscules). Seule Emma peut envoyer un cours à une prof.
function profParNom(texte) {
  const cle = sansAccents(texte.trim());
  if (!cle || !App.estAdmin()) return null;
  return App.donnees.membresListe.find((m) => m.role === "prof" && sansAccents(m.prenom) === cle) || null;
}

// Programmes qui reviennent (au moins 2 cours) : proposés en suggestions et en filtres
function programmesFrequents(min = 2) {
  const compte = new Map();
  for (const c of App.donnees.cours) {
    if (!c.programme) continue;
    const cle = sansAccents(c.programme);
    const x = compte.get(cle) || { nom: c.programme, n: 0 };
    x.n++; compte.set(cle, x);
  }
  return [...compte.values()].filter((x) => x.n >= min).sort((a, b) => b.n - a.n || a.nom.localeCompare(b.nom, "fr")).map((x) => x.nom);
}
let filtreProgramme = null;   // un programme choisi dans les filtres (ou aucun)

function coursFiltres() {
  const mots = sansAccents(rechercheCours).split(/\s+/).filter(Boolean);
  const rubrique = rubriqueCours();
  return App.donnees.cours.filter((c) => dansRubrique(c, rubrique)).filter((c) => {
    if (filtreProgramme && sansAccents(c.programme || "") !== sansAccents(filtreProgramme)) return false;
    if (!mots.length) return true;
    const texte = sansAccents([c.titre, c.programme, nomProf(c), c.prof_texte, c.salle, notesDuCours(c.id), ...stepsDuCours(c.id).map((x) => x.nom)].join(" "));
    return mots.every((m) => texte.includes(m));
  }).sort((a, b) => b.jour.localeCompare(a.jour) || b.id - a.id);
}

// ---------- Liste ----------
function dessinerCours(contenu) {
  const rubrique = rubriqueCours();
  const sous = App.estEleve() ? "Les cours où tu étais, et tes cours à toi"
    : rubrique === "suivis" ? "Les cours que tu as suivis : stages, autres profs…"
    : App.estAdmin() ? "Tes cours donnés, et ceux des profs" : "Les cours que tu as donnés";
  contenu.append(App.entete({ titre: "Cours", surtitre: "Mes sessions", sous: el("span", { class: "sous-entete", text: sous }) },
    App.peutEcrirePrive() ? el("button", { type: "button", class: "bouton-rond", "aria-label": "Noter un cours",
      onclick: () => ouvrirFormulaireCours(null, rubrique === "suivis" ? "perso" : null) }, icone(ICONES.plus, 22, 2.6)) : null));

  // Cours donnés | Cours suivis (Emma et les profs)
  if (rubrique) {
    const changer = (choix) => { ecrireLocal(cleRubriqueCours(), choix); App.redessiner(); window.scrollTo(0, 0); };
    contenu.append(el("div", { class: "segments deux choix-rubrique", role: "group", "aria-label": "Rubrique" },
      el("button", { type: "button", "aria-pressed": rubrique === "donnes" ? "true" : "false", onclick: () => changer("donnes") }, "Cours donnés"),
      el("button", { type: "button", "aria-pressed": rubrique === "suivis" ? "true" : "false", onclick: () => changer("suivis") }, "Cours suivis")));
  }

  const champ = el("input", { type: "search", placeholder: "Un prof, une salle, un step…", "aria-label": "Rechercher un cours",
    value: rechercheCours, autocomplete: "off" });
  champ.addEventListener("input", () => { rechercheCours = champ.value; dessinerListe(); });
  contenu.append(el("label", { class: "champ-recherche" }, icone(ICONES.loupe, 18), champ));

  // Filtres par programme (ceux des cours de la rubrique ouverte)
  const programmes = [...new Map(App.donnees.cours.filter((c) => c.programme && dansRubrique(c, rubrique))
    .map((c) => [sansAccents(c.programme), c.programme])).values()].sort((a, b) => a.localeCompare(b, "fr"));
  if (filtreProgramme && !programmes.some((p) => sansAccents(p) === sansAccents(filtreProgramme))) filtreProgramme = null;
  if (programmes.length) {
    contenu.append(el("div", { class: "filtres defile", role: "group", "aria-label": "Programme" }, programmes.map((p) =>
      el("button", { type: "button", class: "filtre", "aria-pressed": filtreProgramme === p ? "true" : "false",
        onclick: () => { filtreProgramme = filtreProgramme === p ? null : p; App.redessiner(); } }, p))));
  }

  // Cours qu'Emma a notés pour moi : je les valide (ils deviennent mes cours donnés) ou non
  const aValider = rubrique === "donnes" ? App.donnees.cours.filter(aValiderParMoi).sort((a, b) => b.jour.localeCompare(a.jour)) : [];
  if (aValider.length) {
    contenu.append(el("div", { class: "bloc a-valider" },
      el("h2", { text: "À valider · " + aValider.length }),
      el("p", { class: "aide", text: "Emma a noté ces cours avec toi comme prof. Valide-les pour les ajouter à tes cours donnés." }),
      ...aValider.map((c) => el("div", { class: "proposition" }, ticketCours(c), boutonsValidation(c)))));
  }

  const liste = el("div", { class: "liste" });
  contenu.append(liste);

  function dessinerListe() {
    const cours = coursFiltres();
    liste.replaceChildren();
    if (rubrique && !App.donnees.cours.some((c) => dansRubrique(c, rubrique))) {
      liste.append(el("div", { class: "vide", text: rubrique === "suivis"
        ? "Pas encore de cours suivi. Touche + pour noter un stage ou un cours d'une autre prof."
        : "Pas encore de cours donné. Touche + pour noter ton premier cours." }));
      return;
    }
    if (!App.donnees.cours.length) {
      liste.append(el("div", { class: "vide", text: App.estEleve()
        ? "Pas encore de cours. Les cours où ta prof t'a cochée apparaissent ici tout seuls ; touche + pour noter un cours à toi."
        : App.peutEcrirePrive() ? "Pas encore de cours. Touche + pour noter ton premier cours." : "Pas encore de cours." }));
      return;
    }
    if (!cours.length) { liste.append(el("div", { class: "vide", text: "Aucun cours ne correspond." })); return; }
    let moisCourant = null;
    for (const c of cours) {
      const mois = c.jour.slice(0, 7);
      if (mois !== moisCourant) {
        moisCourant = mois;
        liste.append(el("h2", { class: "titre-filet", text: majuscule(formatMois.format(versDate(c.jour))) }));
      }
      liste.append(ticketCours(c));
    }
  }
  dessinerListe();
}

// Un cours = un ticket : talon avec la date (bande vert-or-noir sur le bord, comme un bracelet de soirée),
// puis le titre (ou le prof), la salle et les steps (3 au plus, puis « + 2 »)
function ticketCours(c) {
  const date = versDate(c.jour);
  const vus = stepsDuCours(c.id);
  const montres = vus.slice(0, 3).map((x) => el("span", { class: "puce", text: x.nom }));
  if (vus.length > 3) montres.push(el("span", { class: "puce", text: "+ " + (vus.length - 3) }));
  // En grand : programme · prof (« DCS · Jade ») ; le titre en sous-titre. Sans programme ni prof : le titre en grand.
  const grand = enGrandCours(c);
  const titre = grand || c.titre || "Cours du " + jourCourt(c.jour);
  const sousTitre = grand ? c.titre : null;
  const haut = estDonne(c) && estAMoiCours(c) ? "Ton cours" : estInvitee(c) ? "Invitée par " + invitePar(c) : "";
  const attente = c.personne === App.uid && c.proposee_a ? "En attente de " + (App.prenomMembre(c.proposee_a) || "la prof") : null;
  return el("button", { type: "button", class: "ticket" + (estDonne(c) ? " donne" : ""), onclick: () => ouvrirFicheCours(c.id),
    "aria-label": [jourLong(c.jour), haut, titre, sousTitre, c.salle, pluriel(vus.length, "step")].filter(Boolean).join(", ") },
    el("span", { class: "talon", "aria-hidden": "true" },
      el("span", { class: "talon-semaine", text: formatJourSemaine.format(date).replace(".", "") }),
      el("span", { class: "talon-jour", text: String(Number(c.jour.slice(8, 10))) }),
      el("span", { class: "talon-mois", text: formatMoisCourt.format(date).replace(".", "") })),
    el("span", { class: "trous", "aria-hidden": "true" }),
    el("span", { class: "ticket-corps", "aria-hidden": "true" },
      haut ? el("span", { class: "ticket-haut", text: haut }) : null,
      grand ? el("span", { class: "ticket-prof" }, ...morceauxGrand(c)) : el("span", { class: "ticket-prof", text: titre }),
      sousTitre ? el("span", { class: "ticket-titre", text: sousTitre }) : null,
      c.salle || attente ? el("span", { class: "ticket-meta" },
        c.salle ? el("span", { class: "ticket-salle" }, icone(ICONES.carte, 12, 2.4), c.salle) : null,
        attente ? el("span", { class: "ticket-attente" }, icone(ICONES.horloge, 12, 2.6), attente) : null) : null,
      montres.length ? el("span", { class: "puces petites" }, montres) : el("span", { class: "ticket-salle", text: "Pas de step noté" })));
}

App.enregistrerOnglet("cours", { titre: "Cours", icone: ICONES.cours, visible: () => App.aEspacePrive(), dessiner: dessinerCours });

// ---------- Fiche d'un cours ----------
function ouvrirFicheCours(id, retour = "Cours") {
  App.ouvrirFeuille((c) => remplirFicheCours(c, id, retour), true);
}

function remplirFicheCours(c, id, retour) {
  c.replaceChildren();
  const cours = App.donnees.cours.find((x) => x.id === id);
  if (!cours) { c.append(el("div", { class: "feuille-haut" }, App.boutonRetour(retour)), el("div", { class: "vide", text: "Ce cours n'existe plus (ou tu n'y as plus accès)." })); return; }
  const gere = coursModifiable(cours);
  const suivi = estDonne(cours) && !estAMoiCours(cours) && elevesDuCours(cours.id).includes(App.uid);

  c.append(el("div", { class: "feuille-haut" }, App.boutonRetour(retour),
    gere ? el("button", { type: "button", class: "bouton-principal", onclick: () => ouvrirFormulaireCours(cours.id) }, "Modifier") : null));
  c.append(el("p", { class: "ligne-programme", text: enTeteCours(cours) || etiquetteCours(cours) }));
  if (suivi) c.append(el("div", { class: "puces" }, el("span", { class: "puce verte" }, icone("M5 12l5 5 9-10", 12, 3), "Tu étais là")));
  if (estInvitee(cours)) c.append(el("div", { class: "puces" }, el("span", { class: "puce verte" }, icone("M5 12l5 5 9-10", 12, 3), "Invitée par " + invitePar(cours))));
  c.append(el("h1", { text: jourLong(cours.jour) }));
  if (cours.titre) c.append(el("p", { class: "sous-titre", text: cours.titre }));
  if (cours.salle) c.append(el("p", { class: "sous-titre", text: cours.salle }));
  if (aValiderParMoi(cours)) {
    c.append(el("div", { class: "bloc a-valider" }, el("h2", { text: "À valider" }),
      el("p", { class: "aide", text: "Emma a noté ce cours avec toi comme prof. Si tu le valides, il devient un de tes cours donnés (Emma y est cochée présente) et tu peux le modifier." }),
      boutonsValidation(cours)));
  } else if (cours.personne === App.uid && cours.proposee_a) {
    c.append(el("p", { class: "aide attente" }, "En attente de " + (App.prenomMembre(cours.proposee_a) || "la prof")
      + " : quand elle le valide, ce cours devient un de ses cours donnés et tu y es cochée présente."));
  } else if (cours.personne === App.uid && cours.proposition_refusee) {
    c.append(el("p", { class: "aide" }, (cours.prof_texte || "La prof") + " a répondu « Pas mon cours » : il reste dans tes cours suivis."));
  }

  // Prof d'un cours perso : relié à une fiche, ou tapé à la main
  const prof = !estDonne(cours) && cours.prof_createur_id ? App.createur(cours.prof_createur_id) : null;
  if (prof) {
    c.append(el("button", { type: "button", class: "carte-createur", onclick: () => ouvrirFicheCreateur(prof.id, "Cours") },
      avatar(prof),
      el("span", { class: "ligne-texte" }, el("span", { class: "petit", text: "Prof" }), el("span", { class: "ligne-titre", text: prof.nom })),
      icone(ICONES.chevron, 18, 2.4)));
  }

  // Présences : seulement pour la prof du cours (et Emma)
  if (estDonne(cours) && gere) {
    const eleves = elevesDuCours(cours.id);
    c.append(el("div", { class: "bloc" },
      el("div", { class: "prive-tete" }, el("h2", { text: "Élèves présentes · " + eleves.length }),
        el("button", { type: "button", class: "lien-fermer", onclick: () => ouvrirPresences(cours.id) }, "Modifier")),
      eleves.length
        ? el("div", { class: "puces" }, eleves.map((id) => el("span", { class: "puce", text: App.prenomMembre(id) || "?" })))
        : el("p", { class: "petit", text: "Personne de cochée pour l'instant." }),
      el("p", { class: "aide" }, icone(ICONES.cadenas, 12, 2.4), " Les présentes voient les steps et les créateurs de ce cours. Retirer une élève lui retire l'accès.")));
  }

  // Cours suivi : avec qui (la personne qui l'a noté voit ses invitées)
  if (!estDonne(cours) && cours.personne === App.uid && invitesDuCours(cours.id).length) {
    const inv = invitesDuCours(cours.id);
    c.append(el("div", { class: "bloc" }, el("h2", { text: "Avec qui · " + inv.length }),
      el("div", { class: "puces" }, inv.map((id) => el("span", { class: "puce", text: App.prenomMembre(id) || "?" }))),
      el("p", { class: "aide", text: "Elles voient ce cours dans leurs cours suivis, avec leurs notes à elles." })));
  }

  const vus = stepsDuCours(cours.id);
  const titreSteps = !estDonne(cours) ? "Steps vus" : gere ? "Steps partagés" : "Steps du cours";
  c.append(el("h2", { class: "titre-section", text: titreSteps + " · " + vus.length }));
  c.append(el("div", { class: "liste" }, vus.length
    ? vus.map((v) => v.step ? ligneStep(v.step)
      : el("div", { class: "ligne supprime" }, lettre(null), el("span", { class: "ligne-texte" },
          el("span", { class: "ligne-titre", text: v.nom }), el("span", { class: "ligne-sous", text: "Step supprimé de la base" }))))
    : el("div", { class: "vide", text: "Aucun step noté." })));

  // Créateurs abordés (cours donné)
  const abordes = estDonne(cours) ? createursDuCours(cours.id) : [];
  if (abordes.length) {
    c.append(el("h2", { class: "titre-section", text: "Créateurs abordés" }),
      el("div", { class: "puces" }, abordes.map((cr) => el("button", { type: "button", class: "puce bouton-puce",
        onclick: () => ouvrirFicheCreateur(cr.id, "Cours") }, cr.nom))));
  }

  if (cours.lien_chore && LIEN_VALIDE.test(cours.lien_chore)) {
    let hote = cours.lien_chore;
    try { hote = new URL(cours.lien_chore).hostname.replace(/^www\./, ""); } catch (e) { /* on garde le lien entier */ }
    c.append(el("a", { class: "lien-video", href: cours.lien_chore, target: "_blank", rel: "noopener noreferrer" },
      icone(ICONES.lien, 18, 2), "Voir la choré · " + hote));
  }

  c.append(blocNotesCours(cours.id));

  // Invitée : retirer ce cours de mes cours suivis
  if (estInvitee(cours)) {
    const retirer = el("button", { type: "button", class: "bouton-secondaire" }, "Retirer de mes cours");
    retirer.addEventListener("click", async () => {
      retirer.disabled = true;
      const { error } = await App.client.from("cours_invites").delete().eq("cours_id", cours.id).eq("personne", App.uid);
      if (error) { message(erreurLisible(error), true); retirer.disabled = false; return; }
      await App.chargerTout(); App.fermerFeuille(); message("Cours retiré"); App.rafraichir();
    });
    c.append(el("div", { class: "ligne-boutons" }, retirer));
  }
}

// Mes notes sur un cours : pour moi seule (la prof ne voit pas celles des élèves, les élèves ne voient pas celles de la prof)
function blocNotesCours(coursId) {
  const bloc = el("div", { class: "bloc prive" });
  bloc.append(el("div", { class: "prive-tete" }, el("h2", { class: "titre-biblio", text: "Mes notes" }),
    el("span", { class: "petit toi-seule" }, icone(ICONES.cadenas, 13, 2.4), "Toi seule")));
  const champ = el("textarea", { "aria-label": "Mes notes sur ce cours", maxlength: "3000", placeholder: "Ce que je veux retenir de ce cours…" });
  champ.value = notesDuCours(coursId);
  bloc.append(champ);
  if (App.peutEcrirePrive()) {
    const bouton = el("button", { type: "button", class: "bouton-secondaire", onclick: async () => {
      bouton.disabled = true;
      if (await sauverNotesCours(coursId, champ.value)) message("Notes enregistrées");
      bouton.disabled = false;
    } }, "Enregistrer mes notes");
    bloc.append(el("div", { class: "ligne-boutons" }, bouton));
  } else champ.readOnly = true;
  return bloc;
}

async function sauverNotesCours(coursId, texte) {
  const notes = texte.trim();
  const existe = App.donnees.notesCours.has(coursId);
  try {
    let r;
    if (!notes) r = existe ? await App.client.from("notes_cours").delete().eq("cours_id", coursId) : { error: null };
    else if (existe) r = await App.client.from("notes_cours").update({ notes }).eq("cours_id", coursId).select("cours_id, notes, modifie_le");
    else r = await App.client.from("notes_cours").insert({ cours_id: coursId, notes }).select("cours_id, notes, modifie_le");
    if (r.error) throw r.error;
    if (notes) App.donnees.notesCours.set(coursId, r.data[0]); else App.donnees.notesCours.delete(coursId);
    App.sauverCopie();
    return true;
  } catch (e) {
    message(erreurLisible(e), true);
    return false;
  }
}

// ---------- Présences (tiroir) : cocher les élèves présentes ----------
// Les élèves cochées voient tout de suite les steps et les créateurs du cours.
// Une prof peut aussi être élève dans le cours d'une autre prof (5f) ; jamais dans son propre cours.
function choixEleves(cochees, profDuCours, invitation = false) {
  const zone = el("div", { class: "presences" });
  const recherche = el("input", { type: "search", placeholder: "Chercher", "aria-label": "Chercher une élève ou une prof", autocomplete: "off" });
  const liste = el("div", { class: "bloc-lignes" });
  const mot = invitation ? "invitée" : "présente";
  const eleves = App.donnees.membresListe.filter((m) => ((invitation || m.role === "eleve" || m.role === "prof") && m.id !== profDuCours) || cochees.has(m.id));
  function dessiner() {
    const mots = sansAccents(recherche.value).split(/\s+/).filter(Boolean);
    liste.replaceChildren();
    for (const m of eleves.filter((x) => mots.every((mot) => sansAccents(x.prenom).includes(mot)))) {
      const caseEleve = el("input", { type: "checkbox", checked: cochees.has(m.id), "aria-label": m.prenom });
      caseEleve.addEventListener("change", () => { if (caseEleve.checked) cochees.add(m.id); else cochees.delete(m.id); compte.textContent = pluriel(cochees.size, mot); });
      liste.append(el("label", { class: "ligne ligne-eleve" }, el("span", { class: "avatar-initiales", "aria-hidden": "true", text: m.prenom.slice(0, 2).toUpperCase() }),
        el("span", { class: "ligne-texte" }, el("span", { class: "ligne-titre", text: m.prenom })),
        m.role === "prof" ? el("span", { class: "puce", text: "Prof" }) : null, caseEleve));
    }
    if (!liste.childNodes.length) liste.append(el("p", { class: "petit", text: eleves.length ? "Personne ne s'appelle comme ça." : "Pas encore d'élève inscrite (Emma crée les comptes)." }));
  }
  const compte = el("span", { class: "petit", text: pluriel(cochees.size, mot) });
  recherche.addEventListener("input", dessiner);
  dessiner();
  zone.append(el("label", { class: "champ-recherche" }, icone(ICONES.loupe, 18), recherche), liste, compte);
  return zone;
}

async function enregistrerPresences(coursId, cochees) {
  const avant = new Set(elevesDuCours(coursId));
  for (const id of avant) if (!cochees.has(id)) {
    const { error } = await App.client.from("cours_eleves").delete().eq("cours_id", coursId).eq("eleve", id);
    if (error) throw error;
  }
  const nouvelles = [...cochees].filter((id) => !avant.has(id)).map((id) => ({ cours_id: coursId, eleve: id }));
  if (nouvelles.length) {
    const { error } = await App.client.from("cours_eleves").insert(nouvelles);
    if (error) throw error;
  }
}

async function enregistrerInvitees(coursId, invitees) {
  const avant = new Set(invitesDuCours(coursId));
  for (const id of avant) if (!invitees.has(id)) {
    const { error } = await App.client.from("cours_invites").delete().eq("cours_id", coursId).eq("personne", id);
    if (error) throw error;
  }
  const nouvelles = [...invitees].filter((id) => !avant.has(id)).map((id) => ({ cours_id: coursId, personne: id }));
  if (nouvelles.length) { const { error } = await App.client.from("cours_invites").insert(nouvelles); if (error) throw error; }
}

function ouvrirPresences(coursId) {
  const cochees = new Set(elevesDuCours(coursId));
  App.ouvrirTiroir((c) => {
    const valider = el("button", { type: "button", class: "bouton-principal", onclick: async () => {
      valider.disabled = true;
      try {
        await enregistrerPresences(coursId, cochees);
        await App.chargerTout();
        App.fermerFeuille();
        message("Présences enregistrées");
        App.rafraichir();
      } catch (e) { message(erreurLisible(e), true); valider.disabled = false; }
    } }, "Valider");
    c.append(
      el("span", { class: "tiroir-poignee", "aria-hidden": "true" }),
      el("div", { class: "tiroir-titre" }, el("h1", { text: "Qui était là ?" }),
        el("button", { type: "button", class: "lien-fermer", onclick: App.fermerFeuille }, "Fermer")),
      choixEleves(cochees, (App.donnees.cours.find((x) => x.id === coursId) || {}).personne),
      el("p", { class: "aide" }, icone(ICONES.cadenas, 12, 2.4), " Seules les profs et Emma voient la liste des élèves."),
      el("div", { class: "ligne-boutons" }, valider));
  });
}

// ---------- Valider un cours noté par Emma (5g) ----------
function boutonsValidation(c) {
  const repondre = async (fonction, texte, bouton) => {
    bouton.disabled = true;
    const { error } = await App.client.rpc(fonction, { id_cours: c.id });
    if (error) { message(erreurLisible(error), true); bouton.disabled = false; return; }
    await App.chargerTout();
    App.fermerToutesLesFeuilles();
    App.redessiner();
    message(texte);
  };
  const valider = el("button", { type: "button", class: "bouton-principal" }, "Valider");
  const refuser = el("button", { type: "button", class: "bouton-secondaire" }, "Pas mon cours");
  valider.addEventListener("click", () => repondre("valider_cours", "Ajouté à tes cours donnés", valider));
  refuser.addEventListener("click", () => repondre("refuser_cours", "Cours laissé à Emma", refuser));
  return el("div", { class: "ligne-boutons" }, valider, refuser);
}

// ---------- Formulaire (nouveau cours ou modification) ----------
function ouvrirFormulaireCours(id, typeDepart = null) {
  const cours = id ? App.donnees.cours.find((x) => x.id === id) : null;
  if (id && !cours) { message("Ce cours n'existe plus.", true); return; }
  const dateOuverture = cours ? cours.modifie_le : null;
  // Emma et les profs choisissent : cours donné (par défaut) ou cours perso ; une élève note seulement des cours perso
  let type = cours ? cours.type : !App.estEditrice() ? "perso" : typeDepart || "donne";

  App.ouvrirFeuille((c) => {
    const f = el("form", { class: "formulaire", novalidate: true });
    const zoneErreur = el("p", { class: "erreur", role: "alert" });

    const jour = el("input", { type: "date", required: true, value: cours ? cours.jour : aujourdhui() });
    const titre = el("input", { type: "text", maxlength: "80", value: cours ? cours.titre || "" : "", placeholder: "Ex. Waistline & old school" });
    const prof = el("input", { type: "text", maxlength: "80", list: "liste-createurs", autocomplete: "off",
      value: cours && cours.type === "perso" ? nomProf(cours) : "", placeholder: "Nom du prof" });
    const nomsProposes = [...App.donnees.createurs.map((x) => x.nom), ...(App.estAdmin() ? App.donnees.membresListe.filter((m) => m.role === "prof").map((m) => m.prenom) : [])];
    const listeCreateurs = el("datalist", { id: "liste-createurs" },
      ...[...new Set(nomsProposes)].sort((a, b) => a.localeCompare(b, "fr")).map((n) => el("option", { value: n })));
    const aideProf = el("span", { class: "aide" });
    const majAideProf = () => {
      const cr = createurParNom(prof.value);
      const pm = type === "perso" ? profParNom(prof.value) : null;
      aideProf.replaceChildren(
        el("span", { text: cr ? "✓ Relié à la fiche de " + cr.nom : pm ? "" : "Si le nom est celui d'un créateur de la base, le cours est relié à sa fiche." }),
        pm ? el("span", { class: "relie-compte", text: (cr ? " " : "") + "✓ Envoyé à " + pm.prenom + " (prof de l'appli) : elle pourra le valider pour l'ajouter à ses cours donnés." }) : null);
    };
    prof.addEventListener("input", majAideProf);
    majAideProf();
    const salle = el("input", { type: "text", maxlength: "80", value: cours ? cours.salle || "" : "", placeholder: "Nom de la salle" });
    // Programme : tapé à la main ; ceux qui reviennent sont proposés en un toucher
    const programme = el("input", { type: "text", maxlength: "60", value: cours ? cours.programme || "" : "", placeholder: "Ex. DCS, E&P, cours privé" });
    const suggestions = programmesFrequents();
    const zoneSuggestions = suggestions.length ? el("div", { class: "filtres suggestions", role: "group", "aria-label": "Programmes fréquents" },
      suggestions.map((p) => el("button", { type: "button", class: "filtre", onclick: () => { programme.value = p; } }, p))) : null;
    const lien = el("input", { type: "url", inputmode: "url", autocapitalize: "off", autocorrect: "off", spellcheck: "false",
      value: cours ? cours.lien_chore || "" : "", placeholder: "https://…" });
    const notes = el("textarea", { maxlength: "3000" }); notes.value = cours ? notesDuCours(cours.id) : "";

    // Steps : { csId (ligne déjà enregistrée), stepId (vide si supprimé de la base), nom }
    const choisis = cours ? stepsDuCours(cours.id).map((v) => ({ csId: v.id, stepId: v.step_id, nom: v.nom })) : [];
    const zoneChoisis = el("div", { class: "puces" });
    const rechercheStep = el("input", { type: "search", placeholder: "Chercher un step à ajouter…", "aria-label": "Chercher un step", autocomplete: "off" });
    const resultats = el("div", { class: "liste" });
    // Un cours donné ne partage que des steps communs (jamais un step privé)
    const proposables = () => App.donnees.steps.filter((s) => type === "donne" ? !s.proprietaire : !s.proprietaire || App.estAMoi(s));

    function dessinerChoisis() {
      zoneChoisis.replaceChildren(...choisis.map((x, i) =>
        el("span", { class: "puce choisie" + (x.stepId ? "" : " supprime") }, x.stepId ? x.nom : x.nom + " (supprimé)",
          el("button", { type: "button", class: "retirer", "aria-label": "Retirer " + x.nom,
            onclick: () => { choisis.splice(i, 1); dessinerChoisis(); dessinerResultats(); } }, "✕"))));
      if (!choisis.length) zoneChoisis.append(el("span", { class: "petit", text: "Aucun step pour l'instant." }));
    }
    function dessinerResultats() {
      resultats.replaceChildren();
      const texte = rechercheStep.value.trim();
      if (!texte) return;
      const mots = sansAccents(texte).split(/\s+/).filter(Boolean);
      const dejaLa = new Set(choisis.map((x) => x.stepId).filter(Boolean));
      const trouves = proposables()
        .filter((s) => !dejaLa.has(s.id) && mots.every((m) => sansAccents([s.nom, s.autres_noms].join(" ")).includes(m)))
        .sort((a, b) => a.nom.localeCompare(b.nom, "fr")).slice(0, 8);
      for (const s of trouves) {
        resultats.append(el("button", { type: "button", class: "ligne", onclick: () => {
          choisis.push({ csId: null, stepId: s.id, nom: s.nom });
          rechercheStep.value = "";
          dessinerChoisis(); dessinerResultats();
        } }, lettre(s.etiquette), el("span", { class: "ligne-texte" }, el("span", { class: "ligne-titre", text: "+ " + s.nom }),
          el("span", { class: "ligne-sous", text: sousTitreStep(s) }))));
      }
      // Step absent : Emma et les profs le créent dans la base commune (nom seulement, à compléter dans l'onglet Steps) ;
      // une élève le crée comme step à elle (privé)
      const absent = !proposables().some((s) => sansAccents(s.nom) === sansAccents(texte));
      const commun = App.peutEcrire();
      if (absent && (commun || App.peutEcrirePrive())) {
        const creer = el("button", { type: "button", class: "bouton-secondaire" }, (commun ? "+ Nouveau step « " : "+ Nouveau step privé « ") + texte + " »");
        creer.addEventListener("click", async () => {
          if (texte.length > 80) { message("80 caractères au plus pour le nom d'un step.", true); return; }
          creer.disabled = true;
          const valeurs = commun ? { nom: texte } : { nom: texte, proprietaire: App.uid };
          const { data, error } = await App.client.from("steps").insert(valeurs).select("id, nom").single();
          if (error) { message(erreurLisible(error), true); creer.disabled = false; return; }
          await App.chargerTout();
          choisis.push({ csId: null, stepId: data.id, nom: data.nom });
          rechercheStep.value = "";
          dessinerChoisis(); dessinerResultats();
          message("Step créé : complète-le plus tard dans l'onglet Steps");
        });
        resultats.append(el("div", { class: "ligne-boutons" }, creer));
      }
    }
    rechercheStep.addEventListener("input", dessinerResultats);
    dessinerChoisis();

    // Créateurs abordés (cours donné)
    const abordes = new Set(cours ? createursDuCours(cours.id).map((cr) => cr.id) : []);
    const zoneAbordes = el("div", { class: "puces" });
    const rechercheCreateur = el("input", { type: "search", placeholder: "Chercher un créateur…", "aria-label": "Chercher un créateur abordé", autocomplete: "off" });
    const resultatsCreateurs = el("div", { class: "liste" });
    function dessinerAbordes() {
      zoneAbordes.replaceChildren(...[...abordes].map((idc) => App.createur(idc)).filter(Boolean).sort(parNom).map((cr) =>
        el("span", { class: "puce choisie" }, cr.nom, el("button", { type: "button", class: "retirer", "aria-label": "Retirer " + cr.nom,
          onclick: () => { abordes.delete(cr.id); dessinerAbordes(); } }, "✕"))));
      if (!abordes.size) zoneAbordes.append(el("span", { class: "petit", text: "Aucun pour l'instant." }));
      resultatsCreateurs.replaceChildren();
      const mots = sansAccents(rechercheCreateur.value).split(/\s+/).filter(Boolean);
      if (!mots.length) return;
      for (const cr of App.donnees.createurs.filter((x) => !abordes.has(x.id) && mots.every((m) => sansAccents(x.nom).includes(m))).sort(parNom).slice(0, 6)) {
        resultatsCreateurs.append(el("button", { type: "button", class: "ligne", onclick: () => { abordes.add(cr.id); rechercheCreateur.value = ""; dessinerAbordes(); } },
          avatar(cr, { petit: true }), el("span", { class: "ligne-texte" }, el("span", { class: "ligne-titre", text: "+ " + cr.nom }))));
      }
    }
    rechercheCreateur.addEventListener("input", dessinerAbordes);
    dessinerAbordes();

    // Élèves présentes (cours donné) ; invitées (cours suivi d'Emma ou d'une prof)
    const cochees = new Set(cours ? elevesDuCours(cours.id) : []);
    const invitees = new Set(cours ? invitesDuCours(cours.id) : []);

    // Type de cours (seulement pour un nouveau cours d'Emma ou d'une prof) ; il redessine les champs
    const segType = el("div", { class: "segments deux", role: "group", "aria-label": "Sorte de cours" });
    const zoneChamps = el("div", { class: "formulaire" });
    function dessinerChamps() {
      segType.replaceChildren(...[["donne", "Cours donné"], ["perso", "Cours suivi"]].map(([cle, n]) =>
        el("button", { type: "button", "aria-pressed": type === cle ? "true" : "false", onclick: () => {
          type = cle;
          if (type === "donne") for (let i = choisis.length - 1; i >= 0; i--) { const st = App.donnees.steps.find((x) => x.id === choisis[i].stepId); if (st && st.proprietaire) choisis.splice(i, 1); }
          dessinerChoisis(); dessinerChamps(); majAideProf();
        } }, n)));
      zoneChamps.replaceChildren(...[
        el("label", {}, "Date *", jour),
        el("label", {}, "Titre (facultatif)", titre),
        el("label", {}, "Programme (facultatif)", programme, zoneSuggestions),
        type === "perso" ? el("label", {}, "Prof", prof, listeCreateurs, aideProf) : null,
        el("label", {}, "Salle", salle),
        el("div", { class: "bloc" }, el("h2", { text: type === "donne" ? "Steps partagés" : "Steps vus" }), zoneChoisis, rechercheStep, resultats),
        type === "donne" ? el("div", { class: "bloc" }, el("h2", { text: "Créateurs abordés" }), zoneAbordes, rechercheCreateur, resultatsCreateurs) : null,
        type === "donne" ? el("div", { class: "bloc" }, el("h2", { text: "Élèves présentes" }), choixEleves(cochees, cours ? cours.personne : App.uid),
          el("p", { class: "aide", text: "Les présentes voient les steps, les créateurs abordés et le lien de la choré." })) : null,
        type === "perso" && App.estEditrice() ? el("div", { class: "bloc" }, el("h2", { text: "Avec qui ?" }), choixEleves(invitees, cours ? cours.personne : App.uid, true),
          el("p", { class: "aide", text: "Elles verront ce cours dans leurs cours suivis (avec leurs notes à elles). Ça ne leur ouvre pas de nouveaux steps." })) : null,
        el("label", {}, "Lien de la choré", lien, type === "donne" ? el("span", { class: "aide", text: "Visible par les élèves présentes." }) : null),
        el("label", {}, "Mes notes (toi seule)", notes),
      ].filter(Boolean));
    }
    dessinerChamps();

    const enregistrer = el("button", { type: "submit", class: "bouton-principal" }, "Enregistrer");
    c.append(el("div", { class: "feuille-haut" }, App.boutonRetour("Annuler")),
      el("h1", { text: cours ? "Modifier le cours" : "Nouveau cours" }), f);
    f.append(...[
      !cours && App.estEditrice() ? segType : null,
      zoneChamps,
      zoneErreur,
      el("div", { class: "ligne-boutons" }, enregistrer)].filter(Boolean));
    if (cours) f.append(boutonSupprimerCours(cours));

    f.addEventListener("submit", async (e) => {
      e.preventDefault();
      zoneErreur.textContent = "";
      if (!/^\d{4}-\d{2}-\d{2}$/.test(jour.value)) { zoneErreur.textContent = "La date est obligatoire."; return; }
      const valeurLien = lien.value.trim();
      if (valeurLien && !LIEN_VALIDE.test(valeurLien)) { zoneErreur.textContent = "Le lien doit commencer par https://"; return; }
      const valeurs = { jour: jour.value, titre: titre.value.trim() || null, programme: programme.value.trim() || null,
        salle: salle.value.trim() || null, lien_chore: valeurLien || null };
      if (type === "perso") {
        const cr = createurParNom(prof.value);
        valeurs.prof_texte = prof.value.trim() || null;     // gardé même si relié : utile si la fiche du créateur disparaît
        valeurs.prof_createur_id = cr ? cr.id : null;
      }
      // Emma : un cours suivi dont la prof est une prof de l'appli lui est envoyé à valider (sauf si elle a déjà dit « Pas mon cours »)
      if (type === "perso" && App.estAdmin()) {
        const pm = profParNom(prof.value);
        const memeProf = cours && sansAccents(cours.prof_texte || "") === sansAccents(prof.value);
        valeurs.proposee_a = pm && !(memeProf && cours.proposition_refusee) ? pm.id : null;
        if (pm) valeurs.prof_texte = pm.prenom;   // « jade » → « Jade », comme son compte
        valeurs.proposition_refusee = memeProf ? !!cours.proposition_refusee : false;
      }

      enregistrer.disabled = true;
      try {
        let coursId = cours ? cours.id : null;
        if (cours) {
          const r = await App.modifierFiche("cours", cours.id, valeurs, dateOuverture);
          if (r.conflit) {
            await App.chargerTout();
            zoneErreur.textContent = "Ce cours a été modifié entre-temps (sur un autre téléphone ?). Tes changements ne sont pas enregistrés : copie-les si besoin, puis rouvre le cours.";
            enregistrer.disabled = false;
            return;
          }
        } else {
          const { data, error } = await App.client.from("cours").insert({ ...valeurs, type }).select("id").single();
          if (error) throw error;
          coursId = data.id;
        }
        // Steps : on retire les lignes enlevées, on ajoute les nouvelles
        const gardes = new Set(choisis.map((x) => x.csId).filter(Boolean));
        for (const cs of App.donnees.coursSteps.filter((x) => x.cours_id === coursId && !gardes.has(x.id))) {
          const { error } = await App.client.from("cours_steps").delete().eq("id", cs.id);
          if (error) throw error;
        }
        const nouveaux = choisis.filter((x) => !x.csId && x.stepId).map((x) => ({ cours_id: coursId, step_id: x.stepId }));
        if (nouveaux.length) {
          const { error } = await App.client.from("cours_steps").insert(nouveaux);
          if (error) throw error;
        }
        if (type === "donne") {
          // Créateurs abordés
          const avant = new Set(App.donnees.coursCreateurs.filter((cc) => cc.cours_id === coursId).map((cc) => cc.createur_id));
          for (const idc of avant) if (!abordes.has(idc)) {
            const { error } = await App.client.from("cours_createurs").delete().eq("cours_id", coursId).eq("createur_id", idc);
            if (error) throw error;
          }
          const ajouts = [...abordes].filter((idc) => !avant.has(idc)).map((idc) => ({ cours_id: coursId, createur_id: idc }));
          if (ajouts.length) { const { error } = await App.client.from("cours_createurs").insert(ajouts); if (error) throw error; }
          await enregistrerPresences(coursId, cochees);
        }
        if (type === "perso" && App.estEditrice()) await enregistrerInvitees(coursId, invitees);
        if (notes.value.trim() !== notesDuCours(coursId)) {
          if (!(await sauverNotesCours(coursId, notes.value))) throw new Error("Notes non enregistrées");
        }
        await App.chargerTout();
        App.fermerFeuille();
        message("Cours enregistré");
        App.rafraichir();
        if (!cours) ouvrirFicheCours(coursId);
      } catch (err) {
        zoneErreur.textContent = erreurLisible(err);
        enregistrer.disabled = false;
      }
    });
  });
}

// Suppression en deux appuis (chacune ses propres cours ; Emma aussi les cours donnés des profs)
function boutonSupprimerCours(cours) {
  let confirme = false;
  const bouton = el("button", { type: "button", class: "bouton-danger" }, "Supprimer ce cours");
  bouton.addEventListener("click", async () => {
    if (!confirme) {
      confirme = true;
      bouton.textContent = estDonne(cours) ? "Confirmer (les élèves n'y auront plus accès)" : "Confirmer la suppression";
      bouton.classList.add("confirmer");
      return;
    }
    bouton.disabled = true;
    const { data, error } = await App.client.from("cours").delete().eq("id", cours.id).select("id");
    if (error || !data.length) { message(error ? erreurLisible(error) : "Suppression refusée.", true); bouton.disabled = false; return; }
    await App.chargerTout();
    App.fermerToutesLesFeuilles();
    App.redessiner();
    message("Cours supprimé");
  });
  return el("div", { class: "ligne-boutons" }, bouton);
}
