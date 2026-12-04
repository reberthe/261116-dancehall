# 💃 Riddim (appli dancehall)

Appli pour garder tout le savoir dancehall : steps, crews et créateurs, carte, cours, lexique et histoire.
PWA hébergée sur GitHub Pages, données dans Supabase (offre gratuite).

## 🔧 Réglages faits à la main

Tout le reste est dans les scripts `sql/`.

- **Projet Supabase `261116-dancehall`**, dans l'organisation de Régine, région Europe.
- **Settings → Data API** : « Automatically expose new tables » décoché (fait par Régine). Chaque accès est donné par `grant` dans les scripts.
- **Authentication → Sign In / Providers** : « Allow new users to sign up » décoché (fait par Régine).
- **Organization → Team** : Emma invitée avec le rôle **Developer** (jamais Owner ni Admin).
- **Authentication → Users** : comptes créés à la main (Emma, Jade, une copine de test, un compte de test sans rôle).
- **GitHub** : dépôt public `261116-dancehall` sur le compte de Régine, Emma collaboratrice. **Settings → Pages** : branche `main`, dossier racine.

## 👥 Rôles (depuis le script 13)

- **admin** (Emma) : lit, ajoute, modifie et supprime tout ; voit et gère aussi les cours donnés par les profs.
- **prof** (Jade, Marie, Sophie, Margaux) : voit toute la base commune, ajoute et modifie (ne supprime aucune fiche, mais peut retirer un lien). Donne des cours : coche les élèves présentes, choisit les steps partagés et les créateurs abordés. Ne voit pas les cours des autres profs.
- **eleve** (toutes les autres) : voit seulement les steps des cours où elle était, leurs créateurs et les créateurs abordés ; Lexique, Histoire et lieux pour toutes. Ajoute ses propres steps, privés. Pas de « Modifié par ».
- **Tout le monde** a son espace privé : « Ma bibliothèque », niveau, « À travailler », Mes repères, Mes notes, Ma vidéo, ses steps privés, ses cours perso, ses notes sur un cours. Personne d'autre ne les voit, Emma et les profs comprises.
- **L'accès suit le cours** : une élève retirée d'un cours (ou un cours supprimé) ne voit plus ses steps ; ses notes restent enregistrées et reviennent avec l'accès.
- Un compte qui n'est pas dans la liste des membres ne voit rien.
- Nouvelle élève : compte créé par Emma (Authentication → Users → Add user, « Auto Confirm User »), puis une ligne `'eleve'` dans `donnees/01_membres.sql`.

## 🗄️ Base de données : ordre des scripts (Supabase → SQL Editor)

1. `sql/01_tables.sql`
2. `sql/02_securite.sql`
3. `sql/03_stockage.sql`
4. `donnees/01_membres.sql` ⚠️ **gardé sur l'ordi d'Emma, jamais sur GitHub** (prénoms et e-mails, dépôt public). Rôles : `admin`, `prof`, `eleve`.
5. `sql/05_depart.sql` : données de départ (lieux, créateurs, steps, avec leurs sources)
6. `sql/06_cours_steps_gardes.sql` : un step supprimé reste dans les cours où il a été vu (son nom est gardé). Doit afficher « ok : un step supprimé reste dans le cours »
7. `sql/07_sous_categories.sql` : sous-catégories des steps, rattachées à une étiquette ou à une époque (« Waistline technique » sous Female, « Gun moves » sous New school). Pour en ajouter une : une ligne de plus dans ce script, puis le relancer. Doit afficher « ok : Waistline technique (gyal), Gun moves (new_school) »
8. `sql/08_instagram.sql` : compte Instagram des créateurs (le @ cliquable dans leur fiche). Doit afficher « ok : compte Instagram des créateurs »
9. `sql/11_espace_prive.sql` : colonnes de « Ma bibliothèque » (dans_biblio, Mes repères, Ma vidéo).
10. `sql/12_reprise_bibliotheque.sql` : reprise faite une seule fois (version 4a6). Rejouable sans effet.
11. `sql/13_profs_eleves.sql` : profs et élèves (rôles, cours donnés, présences, steps privés, notes de cours, toutes les règles d'accès de la partie privée et des steps). **Toujours en dernier.** La première fois, il efface les bibliothèques et les cours des élèves (faire une sauvegarde avant) ; ensuite il ne touche plus aux données.
12. `sql/14_appareils.sql` : limite d'appareils (2 par élève, 3 par prof, pas de limite pour Emma).
13. `sql/15_acces_steps.sql` : donner accès à un step sans passer par un cours.
14. `sql/16_vider_champs_createurs.sql` : vide autres noms, année de début, histoire et liens des créateurs (retirés de l'appli en 5d). Doit afficher `encore_remplis = 0`.
15. `sql/17_vider_note_attribution.sql` : vide les notes d'attribution des steps (retirées de l'appli en 5e). Doit afficher `encore_remplies = 0`.
16. `sql/18_programme_validation.sql` : programme d'un cours, cours suivis d'Emma envoyés à la prof pour validation, invitations à un cours suivi. Doit afficher « ok : programme, demandes de validation (… en attente), invitations (…) ».
17. `sql/04_test_securite.sql` : 156 vérifications, toutes les lignes doivent être `ok = true`. Il faut 1 admin, 2 profs et 2 élèves.

⚠️ Si on relance un script plus ancien (01, 02, 03, 06, 07, 08, 11…), relancer ensuite `13_profs_eleves.sql`, `14_appareils.sql`, `15_acces_steps.sql` puis `18_programme_validation.sql` : ce sont eux qui posent les règles d'accès finales. Relancés seuls, les anciens scripts ne donnent jamais plus d'accès (les élèves voient moins, jamais plus), mais l'appli peut ne plus marcher.

## 🚀 Passage à la version 5a (une seule fois, le même soir)

Dans Supabase → SQL Editor, dans cet ordre :
1. `09_sauvegarde.sql` → enregistrer le résultat dans `sauvegarde_AAAA-MM-JJ.json` (avant tout le reste : le script 13 efface les bibliothèques des élèves).
2. `02_securite.sql`, puis `03_stockage.sql` (nouvelles règles de lecture).
3. `06`, `07`, `08`, `11` (02 a remis les droits de départ).
4. `13_profs_eleves.sql`, puis `14_appareils.sql`.
5. `donnees/01_membres.sql` (rôles `prof` et `eleve`).
6. `04_test_securite.sql` : 85 / 85.
7. Publier les fichiers de l'appli 5a sur GitHub.

## 👩‍🏫 Profs et élèves (version 5a)

- **Cours donné** (Emma et les profs, choix par défaut) : date, titre, salle, steps partagés, créateurs abordés, élèves présentes (cases à cocher, avec recherche), lien de la choré. Les présences se changent aussi depuis la fiche (« Modifier » à côté de « Élèves présentes »).
- **Cours perso** : le journal de chacune (stage, autre école). Il n'ouvre aucun accès.
- **Mes notes** sur un cours : toujours pour soi seule (la prof ne voit pas celles des élèves, et inversement).
- **Élève** : une seule liste, « Ma bibliothèque » (steps de ses cours + ses steps à elle, marqués « Privé »), filtres « Mes cours » / « Mes steps ». Le + ouvre directement « Nouveau step ». Dans l'onglet Cours : les cours où elle était (« Tu étais là ») et ses cours perso.
- **Step à moi** (tout le monde) : même formulaire qu'un step commun, sans sources ; créateur choisi dans la liste ou tapé (« Autre »). Il peut porter le nom d'un step commun.
- Emma voit les cours donnés de toutes les profs (présences, steps), pas leurs notes ni leurs steps privés.

## 🔑 Donner accès à un step sans cours (version 5b, script 15)

- Fiche d'un step (Emma et les profs) : bloc « Accès donnés » (« Léa · par Jade ») et bouton **« Donner accès »** : tiroir avec les élèves, une recherche et des cases à cocher.
- L'élève cochée voit le step dans « Ma bibliothèque » (« Partagé par Jade ») et la fiche de son créateur, comme un step de cours. Filtre « De mes profs » : steps des cours + steps partagés.
- Retirer un accès : la prof qui l'a donné, ou Emma (les autres cases sont grisées). Une élève ne peut ni donner ni retirer un accès, ni retirer de sa bibliothèque un step partagé.
- Seulement des steps communs (jamais un step privé), seulement à des comptes élèves.

## 🧑‍🤝‍🧑 Un crew et ses steps (version 5c)

- Formulaire d'un créateur (crew ou personne, nouveau ou en modification) : bloc **« Steps créés »**. On choisit des steps de la base (la recherche indique leur créateur actuel) ou on en crée de nouveaux (« + Nouveau step « … » », nom seulement, à compléter ensuite).
- Un step qui avait déjà un autre créateur change de créateur : un rappel le dit avant d'enregistrer (« ← Bogle »). Retirer un step le laisse en « Créateur inconnu ».
- Steps → Commune → Par créateur : un membre d'un crew (actuel ou ancien) **sans step à son nom n'apparaît plus**. Il reste dans la fiche de son crew et sur la carte.

## ❓ Aide et formulaire d'un créateur (version 5d)

- Pastille du profil → **« Comment ça marche »** : une page d'aide différente pour une élève, une prof et Emma.
- Formulaire d'un créateur (crew ou personne) plus court : Nom → Personne / Crew → Female / Male (/ Mixte) / ? → Époques → **Steps créés** → Vrai nom → Instagram → Lieu.
- Retirés du formulaire et de la fiche : autres noms, année de début, histoire, liens. Ce qui était déjà rempli est **effacé** par `sql/16_vider_champs_createurs.sql` (les colonnes restent, vides).
- Après une restauration d'une sauvegarde d'avant la 5d : relancer `16_vider_champs_createurs.sql`.

## 🎨 Version 5e

- Bouton + : « Dans ma bibliothèque » (à la place de « Un step à moi ») ; partout ailleurs, « privé » (« 21 steps · 2 privés », « + Nouveau step privé « … » », « Ajouté par toi »).
- Formulaire d'un step : époque en boutons Old · Middle · New · ? juste au-dessus de Female · Male · Neutre · ?. Plus de « Note sur l'attribution » (les sources restent).
- Formulaire d'un créateur : époques en boutons Old · Middle · New, on peut en allumer plusieurs.
- **Gun moves** : sous-catégorie de New school (script 07). Elle apparaît quand on choisit New (formulaire et filtres) ; un step qui quitte New school la perd tout seul.
- Photos plus grandes : 52 px dans les listes, 104 px en haut de la fiche d'un créateur. Sans photo, la lettre prend la même place.
- Un step affiché sans son créateur autour (feuille de cours, dé, liste A → Z) montre la **photo du créateur entourée de la couleur F / M / N du step**. Sans photo : la lettre. Dans la fiche du créateur et en « Par créateur » : la lettre.
- Le dé est dessiné comme un vrai dé (face à 5 points).
- Plus de « Niveau » ni d'« À travailler » (fiche, listes, filtres, dé). Les valeurs déjà choisies restent en base mais ne s'affichent plus.
- Aide élève : textes revus.
- Après une restauration d'une sauvegarde d'avant la 5e : relancer `07_sous_categories.sql` puis `17_vider_note_attribution.sql`.

## 🎟️ Cours donnés et cours suivis (version 5f)

- Onglet Cours, pour Emma et les profs : **« Cours donnés | Cours suivis »** en haut (le téléphone garde le dernier choix).
  - Cours donnés : les cours qu'elle a donnés (Emma : aussi ceux de toutes les profs).
  - Cours suivis : ses cours à elle (stages, autres profs…) et les cours d'une autre prof où elle a été cochée présente.
- Le + crée un cours de la rubrique ouverte (« Cours donné » ou « Cours suivi », on peut changer dans le formulaire). La recherche reste dans la rubrique ouverte.
- **Une prof peut être élève** dans le cours d'une autre prof : elle apparaît dans « Qui était là ? » avec l'étiquette « Prof » (jamais dans son propre cours ; Emma n'y est pas). Cochée, elle voit le cours comme une élève (steps, créateurs abordés, choré, ses notes à elle), sans pouvoir le modifier ; ses steps entrent dans sa bibliothèque. Rien à changer dans la base : le test 04 le vérifie.
- Élèves : rien ne change (une seule liste).

## 🗂️ Programme et cours à valider (version 5g, script 18)

- **Programme** d'un cours (DCS, E&P, cours privé…) : tapé à la main, facultatif. Dès qu'un programme sert pour 2 cours, il est proposé en un toucher. Il s'affiche en haut du ticket et dans la fiche, et sert de filtre dans l'onglet Cours (la recherche le trouve aussi). Les élèves présentes le voient.
- **Encoder les cours d'une prof** (Emma seulement) : dans ses Cours suivis, Emma note un cours avec le prénom d'une prof de l'appli comme prof (« ✓ Envoyé à Jade »). Le ticket affiche « En attente de Jade ».
- La prof le voit dans Cours donnés → **« À valider »** :
  - « Valider » : il devient son cours donné (mêmes date, titre, programme, salle, choré, steps communs ; un step privé d'Emma en est retiré), Emma y est cochée présente et garde ses notes ;
  - « Pas mon cours » : il reste dans les cours suivis d'Emma et ne lui est plus proposé (sauf si Emma change la prof).
- Ticket d'un cours (5g2) : le programme en tampon rose, la prof en grand à côté (« DCS JADE »), le titre en gras noir dessous ; la salle (épingle) et « En attente de … » (horloge) sur une ligne. Sans programme ni prof : le titre en grand. Fiche : « DCS · JADE » en haut, puis la date.
- Steps (5g) : un petit repère vidéo noir à droite du nom quand le step a une vidéo (lien en https dans sa fiche) ou quand j'ai mis « Ma vidéo ».
- La base l'impose : seule Emma peut envoyer un cours, seulement à une prof ; seule cette prof peut répondre ; elle ne voit que les steps communs du cours, jamais les notes d'Emma (test 04).

## 👯 Inviter à un cours suivi (version 5h, script 18)

- Emma ou une prof, dans un de ses **cours suivis** (stage, cours d'une autre prof…) : bloc **« Avec qui ? »** pour cocher qui y était aussi (tout le monde sauf elle).
- L'invitée voit le cours dans ses cours suivis avec « Invitée par Emma » : date, titre, programme, prof, salle, choré, et ses notes à elle. Elle peut le **retirer de ses cours**. Elle ne le modifie pas et n'invite personne.
- **Une invitation n'ouvre aucun step** : l'invitée ne voit dans ce cours que les steps qu'elle voit déjà (jamais un step privé). Les élèves ne peuvent pas inviter (elles ne voient pas la liste des membres).
- Si Emma envoie ce cours à la prof et qu'elle le valide, les invitées deviennent présentes dans son cours donné (la prof peut en décocher).
- La base l'impose (test 04) ; les invitations sont dans la sauvegarde (`09`) et la restauration (`10`).

## ✨ Mouvements (version 5i)

- Une fiche s'ouvre en glissant depuis la droite et repart en glissant ; changer d'onglet fait glisser le contenu du côté de l'onglet touché.
- Le tiroir du dé monte du bas ; le dé roule : l'icône tourne et les noms défilent comme une machine à sous avant de se poser sur les steps tirés.
- Les choix à une seule réponse (Cours donnés / Cours suivis, Par créateur / A → Z, Époque…) : le fond noir glisse d'un bouton à l'autre.
- Cases à cocher : la coche se dessine. Message « Enregistré » : il descend avec une petite coche animée. Erreur : le message secoue ; mauvais mot de passe : les champs secouent et passent en rouge.
- « Ajouter à ma bibliothèque » : le bouton passe en magenta avec un petit rebond et une gerbe de points.
- Les boutons s'enfoncent un peu sous le doigt.
- 🍏 Contournement d'un bug d'iOS 26 (version 5i3) : après la fermeture du clavier, la barre du bas pouvait flotter au milieu de l'écran ; l'appli fait recalculer sa position. Si ça arrive encore : faire défiler un peu, ou fermer et rouvrir l'appli.
- 📵 Si **« Réduire les animations »** est activé sur le téléphone (iPhone : Réglages → Accessibilité → Mouvement), plus aucun mouvement : tout s'affiche directement.
- Valeurs reprises des transitions gratuites de [transitions.dev](https://transitions.dev) (licence Transitions.dev : utilisation libre dans nos projets, pas de redistribution de la collection). Rien à installer : quelques lignes dans `style.css` et `app.js`.

## 📱 Appareils (script 14)

- Un appareil = une connexion sur un téléphone ou un ordi (l'appli installée et Safari comptent pour deux). L'appli l'enregistre juste après la connexion.
- Limite : **2 par élève, 3 par prof**, pas de limite pour Emma. Au-delà : « Trop d'appareils, demande à Emma », et l'appareil ne voit rien.
- Se déconnecter libère la place. Une connexion supprimée chez Supabase est oubliée toute seule à la connexion suivante.
- Voir les appareils de chacune (SQL Editor) :
  `select m.prenom, a.appareil, a.ajoute_le from prive.appareils a join prive.membres m on m.id = a.personne order by m.prenom, a.ajoute_le;`
- Téléphone perdu, changé ou compte prêté : déconnecter tous les appareils d'une personne (elle se reconnecte ensuite sur les siens) :
  `delete from auth.sessions where user_id = (select id from prive.membres where prenom = 'PRÉNOM');`
- Limite connue : ça n'empêche pas une élève de se déconnecter et de prêter son mot de passe ; ça empêche d'utiliser un compte à plusieurs en même temps.

## 💾 Sauvegarde (une fois par mois)

L'offre gratuite de Supabase ne fait pas de sauvegarde automatique.
- `sql/09_sauvegarde.sql` (SQL Editor → Run) : copier le résultat dans `sauvegarde_AAAA-MM-JJ.json`, sur l'ordi d'Emma. ⚠️ Jamais sur GitHub : il contient les cours, les présences, les steps privés et la bibliothèque de chacune (profs et élèves), les prénoms et les rôles. Garder les 3 dernières.
- `sql/10_restauration.sql` : seulement en cas de perte des données. Les tables doivent être vides (le script n'écrase jamais rien) ; coller la sauvegarde à la place de `COLLER_ICI`.
- Les photos ne sont pas dans la sauvegarde.
- Dans un projet neuf : lancer **tous les scripts, 01 à 13, AVANT** la restauration (sinon 12 et 13 feraient leur reprise sur les données restaurées : 13 effacerait les bibliothèques des élèves).
- Une sauvegarde d'avant le script 13 (version 1) se restaure aussi : editrice devient prof, lectrice devient eleve, et les notes des cours passent dans « notes de cours ».
- Un rappel arrive le 1er de chaque mois à 18 h 35 (tâche programmée « Rappel sauvegarde Riddim »).

Dans la base, les étiquettes gardent leurs noms techniques (`man`, `gyal`) ; l'appli les affiche « Male » (M) et « Female » (F).

## 🎥 Vidéos (Google Drive)

- Dossier « Riddim – vidéos », sur un compte Google dédié à l'appli (à la place du Drive perso d'Emma ; fichiers déplacés par « transfert de propriété », pour garder les mêmes liens).
- `Steps` et chaque dossier de cours donné : partagés **« Tous les utilisateurs disposant du lien », en Lecteur**. Plus de demandes d'accès à accepter ; le lien n'apparaît dans l'appli qu'aux personnes qui ont accès (lien de la choré : seulement les présentes). Limite : un lien transféré s'ouvre chez n'importe qui.
- `Cours (privé)` : reste en accès restreint (Emma seule).
- Règles de rangement dans le document « 📌 Comment ranger les vidéos » du dossier.

Tous les scripts sont rejouables sans erreur.

## 📁 Fichiers de l'appli

- `index.html`, `style.css` (couleurs, lettres d'affiche, tickets, frise…)
- `config.js` : adresse du projet et clé publique (jamais de clé secrète)
- `app.js` : connexion, chargement des données, onglets, fiches, photos (liens signés), mouvements (glissements, pilule des choix, messages)
- `steps.js` : onglet Steps (« Commune | Ma bibliothèque », filtres sur une ligne, tri « Par créateur | A → Z », dé avec réglages), fiche d'un step avec son bloc « Ma bibliothèque »
- `createurs.js` : liste des créateurs (mode « Liste » de l'onglet Carte), fiches crew et personne, membres, photos de profil (avec cadrage)
- `cours.js` : onglet Cours (privé, pour chaque membre, copines comprises : chacune ne voit que ses cours ; un ticket par cours)
- `savoir.js` : onglet Savoir (lexique en dictionnaire avec un A-Z sur le côté, histoire en frise par époque avec les créateurs concernés)
- `carte.js` : onglet Carte (titre JAMAÏQUE caché au zoom, filtres dans un bouton, bulles des villes puis des quartiers, « Lieu inconnu » au centre de la Jamaïque), lieux (création, renommage, suppression)
- `fonts/` : police d'affiche Anton (`anton-latin-400.woff2`) et sa licence (`OFL.txt`)

- `sw.js` : service worker (l'appli s'ouvre sans réseau, bandeau « Nouvelle version »)
- `manifest.json` et `icones/` : nom « Riddim » et icône (vinyle) de l'appli installée

⚠️ À chaque nouvelle version : changer **`VERSION` dans `sw.js`** et **tous les `?v=` dans `index.html`**, avec la même valeur (ex. `4a1`).

## 📱 Installer l'appli sur iPhone

- Dans Safari : ouvrir l'adresse de l'appli → bouton Partager → « Sur l'écran d'accueil ».
- Pour changer le nom ou l'icône d'une appli déjà installée : la supprimer de l'écran d'accueil, puis la réinstaller depuis Safari (il faudra se reconnecter).

## 🤖 Installer l'appli sur Android (version 4a8)

- Dans Chrome : ouvrir l'adresse de l'appli → menu ⋮ → « Ajouter à l'écran d'accueil » → « Installer ». Chrome propose parfois lui-même l'installation dans une petite barre en bas.
- Icône Android : `icones/icone-maskable-512.png` (le vinyle un peu plus petit, pour qu'aucune forme d'icône ne le coupe).
- **Bouton retour d'Android** (ou geste retour) : il ferme la fiche, le tiroir ou le panneau du lieu ouvert au-dessus. Rien d'ouvert : il quitte l'appli.
- Clavier : depuis Chrome 108, Chrome sur Android réagit au clavier comme Safari sur iPhone (rien à régler).
- Appui long sur la carte : géré par Chrome lui-même sur Android (sur iPhone, Leaflet le simule).
- Mêmes règles que sur iPhone : copie hors connexion effacée à la déconnexion, mises à jour par le bandeau « Nouvelle version disponible ».

## 📴 Hors connexion

- Tout se lit sans réseau (copie des données sur le téléphone, effacée à la déconnexion), en lecture seule.
- Pas de photos ni de fond de carte sans réseau (règle d'OpenStreetMap).
- Le service worker ne garde jamais les réponses de Supabase, de la carte ni de Nominatim.

## 📷 Photos de profil

- Dossier fermé `photos` : `createurs/<identifiant>.jpg`, JPEG de 400 × 400, cadré et réduit sur le téléphone avant l'envoi.
- Affichées par des liens signés valables 1 h.
- Remplacer une photo écrase l'ancienne. Seule Emma peut supprimer une photo.

## 🧪 Pages de test (étape 1)

- `test/carte.html` : carte, bulles, appui long, recherche Nominatim
- `test/photo.html` : réduction d'une photo d'iPhone à 400 × 400

## 📚 Bibliothèques (versions figées, avec empreinte)

- supabase-js 2.119.0
- Leaflet 1.9.4

## 📚 Ma bibliothèque (version 4a6)

- En haut de l'onglet Steps : « Commune » (tous les steps) ou « Ma bibliothèque » (les miens). Le choix est gardé sur le téléphone, pour chaque compte ; au départ, Ma bibliothèque si elle n'est pas vide.
- Ma bibliothèque = les steps notés dans mes cours (tout seuls) + ceux ajoutés à la main (« Ajouter à ma bibliothèque » dans la fiche).
- Fiche : historique des cours où je l'ai vu, niveau, À travailler, Mes repères, Notes, Ma vidéo (un lien `https://`). « Retirer » seulement pour un step ajouté à la main ; ses infos sont gardées.
- 🔒 Ma vidéo : le lien est caché aux autres, mais la vidéo n'est privée que si elle n'est pas partagée « à tous ceux qui ont le lien » dans Drive.
- Dé : combien (1, 2, 3, 5, 10), parmi Ma bibliothèque ou la Commune, Female / Male / Neutre, priorité « À travailler » (ils sortent 3 fois plus souvent). Réglages gardés sur le téléphone.
- Les copines ont le même espace privé (bibliothèque, cours). Elles ne créent pas de step : dans un cours, seulement des steps déjà dans la base.

## ➕ Bouton + et créateurs sans step (version 4a7)

- Le **+** de l'onglet Steps (Emma et Jade) ouvre « Ajouter » : un step, une personne ou un crew. Le formulaire s'ouvre avec le bon type déjà choisi.
- Dans la **Commune**, tri « Par créateur » : les créateurs et crews qui n'ont encore aucun step apparaissent aussi, à leur place dans l'ordre alphabétique, avec « Pas encore de step » (on touche pour ouvrir leur fiche).
- Ils suivent les filtres : Female / Male selon leur étiquette (un crew mixte passe dans les deux), époques, recherche sur le nom et les autres noms.
- Ils n'apparaissent pas en A → Z, dans Ma bibliothèque, ni avec « À travailler », Neutre ou une sous-catégorie (ces filtres portent sur des steps).
- Le compte en haut de la liste les indique : « 21 steps · 6 sans step ».

## 🎨 Style (version 4a5)

- Fond sable, boutons et choix actifs en **noir**. Female = magenta (F), Male = vert (M), Neutre = beige (N).
- L'or seulement pour l'onglet actif, le dé et les bandes du drapeau.
- Chaque onglet a son rappel de la Jamaïque : bandes en coin (Steps), gros titre JAMAÏQUE (Carte), tickets « bracelet de soirée » (Cours), drapeau en filigrane (Savoir).
- Titres en lettres d'affiche : police **Anton** (@fontsource/anton 5.3.0, licence libre SIL OFL 1.1, texte dans `fonts/OFL.txt`).
  Le fichier est dans l'appli : il marche sans réseau et rien n'est demandé à Google.
- La maquette de référence : rangée « ✅ Ce qu'on a retenu » de la maquette (Steps J1, Carte, Cours bracelet, Savoir + Jamaïque).

## 🗺️ Carte et lieux

- Fond de carte : OpenStreetMap standard, jamais gardé hors connexion (règle d'OpenStreetMap).
- Recherche d'un lieu : Nominatim, seulement en touchant « Chercher », au plus une recherche toutes les 1,5 s, limitée à la Jamaïque.
- Un lieu = un quartier ou une ville, jamais une adresse. Emma et Jade créent et renomment ; seule Emma supprime un lieu qui n'est pas utilisé.

## ©️ Données de la carte

Fond de carte et recherche de lieux : © OpenStreetMap (contributeurs), licence ODbL.
