-- 04_test_securite.sql
-- Test des règles d'accès (version profs et élèves, script 13), en se faisant passer pour chaque compte.
-- À lancer dans Supabase → SQL Editor, après 13_profs_eleves.sql, 14_appareils.sql, 15_acces_steps.sql, 18_programme_validation.sql et donnees/01_membres.sql.
-- Il faut : 1 admin, 2 profs et 2 élèves dans prive.membres (les comptes réels servent ; seules des lignes « __test__ » sont créées).
-- Rejouable : les lignes de test sont supprimées à la fin. Résultat attendu : toutes les lignes avec ok = true.

create temp table if not exists resultats (n int, compte text, test text, ok boolean);
truncate resultats;

do $$
declare
  emma uuid := (select id from prive.membres where role = 'admin' order by prenom limit 1);
  prof_a uuid := (select id from prive.membres where role = 'prof' order by prenom limit 1);
  prof_b uuid := (select id from prive.membres where role = 'prof' order by prenom offset 1 limit 1);
  eleve1 uuid := (select id from prive.membres where role = 'eleve' order by prenom limit 1);
  eleve2 uuid := (select id from prive.membres where role = 'eleve' order by prenom offset 1 limit 1);
  inconnu uuid := gen_random_uuid();   -- un compte connecté qui n'est pas membre
  prenom_emma text; prenom_prof_a text;
  noms text[] := '{}'; comptes text[] := '{}'; oks boolean[] := '{}';
  id_crew bigint; id_pers bigint; id_autre bigint; id_step_a bigint; id_step_b bigint; id_prive_e1 bigint;
  id_lex bigint; id_hist bigint; id_cours_donne bigint; id_journal_a bigint; id_cours_2 bigint; id_tmp bigint;
  id_propose bigint; id_propose2 bigint; id_prive_emma bigint; id_invite bigint;
  s_prof_a uuid := gen_random_uuid(); s_prof_b uuid := gen_random_uuid(); s_eleve1 uuid := gen_random_uuid(); s_eleve2 uuid := gen_random_uuid();
  nb int; ok boolean; txt text;
begin
  if emma is null or prof_b is null or eleve2 is null then
    raise exception 'Il faut 1 compte admin, 2 comptes prof et 2 comptes eleve dans prive.membres (voir donnees/01_membres.sql)';
  end if;
  select prenom into prenom_emma from prive.membres where id = emma;
  select prenom into prenom_prof_a from prive.membres where id = prof_a;
  perform set_config('request.jwt.claims', '{}', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- ---------- Appareils de test (script 14) : une connexion enregistrée pour chaque prof et élève ----------
  insert into prive.appareils (session_id, personne, appareil) values
    (s_prof_a, prof_a, '__test__'), (s_prof_b, prof_b, '__test__'), (s_eleve1, eleve1, '__test__'), (s_eleve2, eleve2, '__test__');

  -- ---------- Lignes de test (créées sans passer par l'API) ----------
  insert into public.createurs (type, nom, cree_par) values ('crew', '__test__ crew', emma) returning id into id_crew;
  insert into public.createurs (type, nom, etiquette, cree_par) values ('personne', '__test__ personne', 'gyal', emma) returning id into id_pers;
  insert into public.createurs (type, nom, cree_par) values ('personne', '__test__ autre', emma) returning id into id_autre;
  insert into public.membres_crew (crew_id, personne_id) values (id_crew, id_pers);
  insert into public.steps (nom, createur_id, cree_par) values ('__test__ step A', id_crew, emma) returning id into id_step_a;
  insert into public.steps (nom, createur_id, cree_par) values ('__test__ step B', id_autre, emma) returning id into id_step_b;
  insert into public.steps (nom, proprietaire) values ('__test__ privé E1', eleve1) returning id into id_prive_e1;
  insert into public.steps (nom, proprietaire) values ('__test__ privé Emma', emma) returning id into id_prive_emma;
  insert into public.lexique (terme, definition, cree_par) values ('__test__ terme', 'définition', emma) returning id into id_lex;
  insert into public.histoire (titre, texte, cree_par) values ('__test__ histoire', 'texte', emma) returning id into id_hist;
  insert into public.histoire_createurs values (id_hist, id_crew), (id_hist, id_autre);
  insert into public.cours (personne, jour, type, titre) values (prof_a, current_date, 'donne', '__test__ cours donné') returning id into id_cours_donne;
  insert into public.cours_eleves values (id_cours_donne, eleve1), (id_cours_donne, emma);
  insert into public.cours_steps (cours_id, step_id) values (id_cours_donne, id_step_a);
  insert into public.cours_createurs values (id_cours_donne, id_pers);
  insert into public.notes_cours (personne, cours_id, notes) values (prof_a, id_cours_donne, 'note de la prof');
  insert into public.cours (personne, jour, titre) values (prof_a, current_date, '__test__ journal A') returning id into id_journal_a;
  insert into public.notes_cours (personne, cours_id, notes) values (prof_a, id_journal_a, 'journal');
  insert into public.cours (personne, jour, titre) values (eleve2, current_date, '__test__ journal E2');
  insert into public.perso_steps (personne, step_id, notes, dans_biblio) values (eleve1, id_step_a, 'note élève', true);

  reset role;
  -- =================== EMMA (admin) ===================
  perform set_config('request.jwt.claim.sub', emma::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', emma, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where nom like '__test__%' and proprietaire is null; ok := (nb = 2);
  comptes := comptes || text 'Emma'; noms := noms || text 'voit les 2 steps communs de test'; oks := oks || ok;
  select count(*) into nb from public.steps where nom like '__test__%' and proprietaire is not null and proprietaire <> emma; ok := (nb = 0);
  comptes := comptes || text 'Emma'; noms := noms || text 'ne voit pas le step privé d''une élève'; oks := oks || ok;
  begin insert into public.steps (nom) values ('__test__ step Emma'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'ajoute un step'; oks := oks || ok;
  update public.steps set chanson = 'test' where id = id_step_a; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'modifie un step'; oks := oks || ok;
  select prenom into txt from public.modifications where table_nom = 'steps' and fiche_id = id_step_a; ok := (txt = prenom_emma);
  comptes := comptes || text 'Emma'; noms := noms || text 'voit « modifié par Emma »'; oks := oks || ok;
  delete from public.steps where nom = '__test__ step Emma'; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'supprime un step'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_cours_donne; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'voit le cours donné de la prof A'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_journal_a; ok := (nb = 0);
  comptes := comptes || text 'Emma'; noms := noms || text 'ne voit pas le journal (cours perso) de la prof A'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_cours_donne and personne = prof_a; ok := (nb = 0);
  comptes := comptes || text 'Emma'; noms := noms || text 'ne voit pas les notes de cours de la prof A'; oks := oks || ok;
  begin insert into public.cours_eleves (cours_id, eleve) values (id_cours_donne, eleve2); delete from public.cours_eleves where cours_id = id_cours_donne and eleve = eleve2; get diagnostics nb = row_count; ok := (nb = 1); exception when others then ok := false; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'coche puis décoche une élève sur le cours de la prof A'; oks := oks || ok;
  begin update public.createurs set etiquette = 'mixte' where id = id_pers; ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'la base refuse « mixte » pour une personne'; oks := oks || ok;
  begin update public.steps set liens = array['http://exemple.com'] where id = id_step_a; ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'la base refuse un lien sans https'; oks := oks || ok;
  begin insert into public.lieux (type, nom, latitude, longitude) values ('quartier', '__test__ quartier', 18, -77); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'la base refuse un quartier sans ville'; oks := oks || ok;

  reset role;
  -- =================== PROF A ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where nom like '__test__%'; ok := (nb = 2);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit les 2 steps communs, pas le step privé de l''élève'; oks := oks || ok;
  begin insert into public.steps (nom) values ('__test__ step prof'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'ajoute un step commun'; oks := oks || ok;
  update public.steps set chanson = 'prof' where id = id_step_a; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'modifie un step'; oks := oks || ok;
  delete from public.steps where id = id_step_b; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne peut pas supprimer un step'; oks := oks || ok;
  select count(*) into nb from public.modifications where table_nom = 'steps' and fiche_id = id_step_a; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit « modifié par »'; oks := oks || ok;
  select count(*) into nb from public.cours_eleves where cours_id = id_cours_donne; ok := (nb = 2);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit les présences de son cours'; oks := oks || ok;
  begin insert into public.cours_eleves (cours_id, eleve) values (id_cours_donne, eleve2); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'coche une élève'; oks := oks || ok;
  delete from public.cours_eleves where cours_id = id_cours_donne and eleve = eleve2; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'la décoche'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_cours_donne; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit sa note sur son cours'; oks := oks || ok;
  begin insert into public.cours (jour, type, titre) values (current_date, 'donne', '__test__ cours prof 2') returning id, prof_texte into id_cours_2, txt; ok := (txt = prenom_prof_a); exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'crée un cours donné, signé de son prénom'; oks := oks || ok;
  begin insert into public.cours_steps (cours_id, step_id) values (id_cours_2, id_step_b); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'y ajoute un step commun'; oks := oks || ok;
  begin insert into public.cours_createurs (cours_id, createur_id) values (id_cours_2, id_autre); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'y ajoute un créateur abordé'; oks := oks || ok;
  select count(*) into nb from public.liste_membres() where id = eleve1 and role = 'eleve'; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit la liste des membres (pour les présences)'; oks := oks || ok;
  select count(*) into nb from public.perso_steps where personne = eleve1; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne voit pas la bibliothèque d''une élève'; oks := oks || ok;
  select count(*) into nb from public.cours where titre = '__test__ journal E2'; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne voit pas le cours perso d''une élève'; oks := oks || ok;
  begin insert into public.steps (nom, proprietaire) values ('__test__ privé prof', prof_a) returning id into id_tmp; select count(*) into nb from public.modifications where table_nom = 'steps' and fiche_id = id_tmp; ok := (nb = 0); exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'crée un step privé, sans « modifié par »'; oks := oks || ok;

  reset role;
  -- =================== PROF B ===================
  perform set_config('request.jwt.claim.sub', prof_b::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_b, 'role', 'authenticated', 'session_id', s_prof_b)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id = id_cours_donne; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne voit pas le cours donné de la prof A'; oks := oks || ok;
  begin insert into public.cours_eleves (cours_id, eleve) values (id_cours_donne, eleve2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas y cocher une élève'; oks := oks || ok;
  begin insert into public.cours_steps (cours_id, step_id) values (id_cours_donne, id_step_b); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas y ajouter un step'; oks := oks || ok;
  update public.cours set salle = 'x' where id = id_cours_donne; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas le modifier'; oks := oks || ok;
  delete from public.cours where id = id_cours_donne; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas le supprimer'; oks := oks || ok;
  select count(*) into nb from public.cours_eleves where cours_id = id_cours_donne; ok := (nb = 0); select count(*) into nb from public.notes_cours where cours_id = id_cours_donne; ok := ok and (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne voit pas les présences ni les notes de la prof A'; oks := oks || ok;
  select count(*) into nb from public.steps where nom = '__test__ privé prof'; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne voit pas le step privé de la prof A'; oks := oks || ok;

  reset role;
  -- =================== ÉLÈVE 1 (présente au cours de la prof A) ===================
  perform set_config('request.jwt.claim.sub', eleve1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve1, 'role', 'authenticated', 'session_id', s_eleve1)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where id = id_step_a; ok := (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit le step du cours'; oks := oks || ok;
  select count(*) into nb from public.steps where id = id_step_b; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit pas l''autre step commun'; oks := oks || ok;
  select count(*) into nb from public.steps where id = id_prive_e1; ok := (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit son step privé'; oks := oks || ok;
  select count(*) into nb from public.createurs where id in (id_crew, id_pers); ok := (nb = 2);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit le crew du step et la personne abordée'; oks := oks || ok;
  select count(*) into nb from public.createurs where id = id_autre; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit pas un créateur non partagé'; oks := oks || ok;
  select count(*) into nb from public.membres_crew where crew_id = id_crew; ok := (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit le lien entre le crew et son membre'; oks := oks || ok;
  select prof_texte into txt from public.cours where id = id_cours_donne; ok := (txt = prenom_prof_a);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit le cours, avec le prénom de la prof'; oks := oks || ok;
  select count(*) into nb from public.cours_steps where cours_id = id_cours_donne; ok := (nb = 1); select count(*) into nb from public.cours_createurs where cours_id = id_cours_donne; ok := ok and (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit les steps et les créateurs du cours'; oks := oks || ok;
  select count(*) into nb from public.cours_eleves where cours_id = id_cours_donne; ok := (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit seulement SA présence (pas les autres)'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_cours_donne; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit pas la note de la prof'; oks := oks || ok;
  begin insert into public.notes_cours (cours_id, notes) values (id_cours_donne, 'note élève'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'écrit sa note sur le cours suivi'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_cours_2; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit pas le 2e cours de la prof A'; oks := oks || ok;
  begin insert into public.steps (nom) values ('__test__ step élève'); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas créer de step commun'; oks := oks || ok;
  begin insert into public.steps (nom, proprietaire, createur_id) values ('__test__ privé E1 bis', eleve1, id_crew); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'crée un step privé'; oks := oks || ok;
  begin insert into public.steps (nom, proprietaire) values ('__test__ step B', eleve1); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'peut nommer un step privé comme un step commun qu''elle ne voit pas'; oks := oks || ok;
  begin insert into public.steps (nom, proprietaire, createur_id) values ('__test__ privé E1 ter', eleve1, id_autre); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas relier son step à un créateur non partagé'; oks := oks || ok;
  begin insert into public.steps (nom, proprietaire) values ('__test__ privé usurpé', eleve2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas créer un step privé au nom d''une autre'; oks := oks || ok;
  update public.steps set chanson = 'x' where id = id_step_a; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas modifier un step commun'; oks := oks || ok;
  begin insert into public.cours (jour, type, titre) values (current_date, 'donne', '__test__ faux cours'); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas créer de cours donné'; oks := oks || ok;
  begin insert into public.cours (jour, titre) values (current_date, '__test__ journal E1') returning id into id_tmp; ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'crée un cours perso'; oks := oks || ok;
  begin insert into public.cours_steps (cours_id, step_id) values (id_tmp, id_step_b); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas y mettre un step qu''elle ne voit pas'; oks := oks || ok;
  begin insert into public.cours_steps (cours_id, step_id) values (id_tmp, id_step_a); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'peut y mettre le step du cours'; oks := oks || ok;
  begin insert into public.cours_eleves (cours_id, eleve) values (id_cours_2, eleve1); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas se cocher elle-même à un cours'; oks := oks || ok;
  begin insert into public.perso_steps (step_id, dans_biblio) values (id_step_b, true); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas ajouter à sa biblio un step qu''elle ne voit pas'; oks := oks || ok;
  select count(*) into nb from public.modifications; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit pas « modifié par »'; oks := oks || ok;
  select count(*) into nb from public.lexique where id = id_lex; ok := (nb = 1); select count(*) into nb from public.histoire where id = id_hist; ok := ok and (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'voit le lexique et l''histoire'; oks := oks || ok;
  select count(*) into nb from public.histoire_createurs where histoire_id = id_hist; ok := (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'dans l''histoire, voit seulement les créateurs partagés'; oks := oks || ok;
  select count(*) into nb from public.liste_membres(); ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'n''a pas accès à la liste des membres'; oks := oks || ok;
  select role into txt from public.mon_profil(); ok := (txt = 'eleve');
  comptes := comptes || text 'Élève 1'; noms := noms || text 'son profil dit « eleve »'; oks := oks || ok;

  reset role;
  -- =================== PROF A retire l'élève 1 du cours ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  delete from public.cours_eleves where cours_id = id_cours_donne and eleve = eleve1; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'retire l''élève 1'; oks := oks || ok;

  reset role;
  -- =================== ÉLÈVE 1 (après le retrait) ===================
  perform set_config('request.jwt.claim.sub', eleve1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve1, 'role', 'authenticated', 'session_id', s_eleve1)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where id = id_step_a; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit plus le step du cours'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_cours_donne; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit plus le cours'; oks := oks || ok;
  select count(*) into nb from public.perso_steps where step_id = id_step_a; ok := (nb = 1);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'garde ses notes sur le step (elles reviendront avec l''accès)'; oks := oks || ok;

  reset role;
  -- =================== ÉLÈVE 2 (pas venue au cours) ===================
  perform set_config('request.jwt.claim.sub', eleve2::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve2, 'role', 'authenticated', 'session_id', s_eleve2)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where nom like '__test__%'; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne voit aucun step de test (ni communs ni privés)'; oks := oks || ok;
  select count(*) into nb from public.cours where titre like '__test__%'; ok := (nb = 1);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'voit seulement son propre cours (ni le cours donné, ni celui de l''élève 1)'; oks := oks || ok;
  select count(*) into nb from public.createurs where nom like '__test__%'; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne voit aucun créateur de test'; oks := oks || ok;
  select count(*) into nb from public.lexique where id = id_lex; ok := (nb = 1);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'voit le lexique'; oks := oks || ok;

  reset role;
  -- =================== ACCÈS DIRECT : la prof A donne le step B à l'élève 2 (script 15) ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  begin insert into public.acces_steps (step_id, eleve) values (id_step_b, eleve2); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'donne accès au step B à l''élève 2'; oks := oks || ok;
  begin insert into public.acces_steps (step_id, eleve) values (id_prive_e1, eleve2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne peut pas donner accès à un step privé'; oks := oks || ok;
  begin insert into public.acces_steps (step_id, eleve) values (id_step_a, prof_b); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne peut pas donner accès à une prof'; oks := oks || ok;
  select prenom_donneur into txt from public.acces_steps where step_id = id_step_b and eleve = eleve2; ok := (txt = prenom_prof_a);
  comptes := comptes || text 'Prof A'; noms := noms || text 'l''accès est signé de son prénom (rempli par la base)'; oks := oks || ok;

  reset role;
  -- =================== ACCÈS DIRECT : prof B ===================
  perform set_config('request.jwt.claim.sub', prof_b::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_b, 'role', 'authenticated', 'session_id', s_prof_b)::text, true);
  set local role authenticated;
  select count(*) into nb from public.acces_steps where step_id = id_step_b; ok := (nb = 1);
  comptes := comptes || text 'Prof B'; noms := noms || text 'voit l''accès donné par la prof A'; oks := oks || ok;
  delete from public.acces_steps where step_id = id_step_b; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas le retirer'; oks := oks || ok;

  reset role;
  -- =================== ACCÈS DIRECT : élève 2 ===================
  perform set_config('request.jwt.claim.sub', eleve2::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve2, 'role', 'authenticated', 'session_id', s_eleve2)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where id = id_step_b; ok := (nb = 1); select count(*) into nb from public.createurs where id = id_autre; ok := ok and (nb = 1);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'voit le step partagé et son créateur'; oks := oks || ok;
  select prenom_donneur into txt from public.acces_steps where step_id = id_step_b; ok := (txt = prenom_prof_a);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'voit son accès, avec le prénom de la prof'; oks := oks || ok;
  delete from public.acces_steps where step_id = id_step_b; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne peut pas retirer l''accès'; oks := oks || ok;
  begin insert into public.acces_steps (step_id, eleve) values (id_step_a, eleve2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne peut pas se donner accès à un autre step'; oks := oks || ok;
  begin insert into public.perso_steps (step_id, niveau) values (id_step_b, 'en_cours'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 2'; noms := noms || text 'peut l''ajouter à sa bibliothèque (niveau, notes)'; oks := oks || ok;

  reset role;
  -- =================== ACCÈS DIRECT : élève 1 (pas concernée) ===================
  perform set_config('request.jwt.claim.sub', eleve1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve1, 'role', 'authenticated', 'session_id', s_eleve1)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where id = id_step_b; ok := (nb = 0); select count(*) into nb from public.acces_steps; ok := ok and (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne voit pas le step partagé avec l''élève 2'; oks := oks || ok;

  reset role;
  -- =================== ACCÈS DIRECT : la prof A retire l'accès ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  delete from public.acces_steps where step_id = id_step_b and eleve = eleve2; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'retire l''accès'; oks := oks || ok;

  reset role;
  -- =================== ACCÈS DIRECT : élève 2 après le retrait ===================
  perform set_config('request.jwt.claim.sub', eleve2::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve2, 'role', 'authenticated', 'session_id', s_eleve2)::text, true);
  set local role authenticated;
  select count(*) into nb from public.steps where id = id_step_b; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne voit plus le step'; oks := oks || ok;

  reset role;
  -- =================== PROF ÉLÈVE : la prof A coche la prof B à son cours (5f) ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  begin insert into public.cours_eleves (cours_id, eleve) values (id_cours_donne, prof_b); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'coche la prof B présente à son cours'; oks := oks || ok;

  reset role;
  -- =================== PROF ÉLÈVE : prof B présente au cours de la prof A ===================
  perform set_config('request.jwt.claim.sub', prof_b::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_b, 'role', 'authenticated', 'session_id', s_prof_b)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id = id_cours_donne; ok := (nb = 1);
  comptes := comptes || text 'Prof B'; noms := noms || text 'voit le cours de la prof A'; oks := oks || ok;
  select count(*) into nb from public.cours_steps where cours_id = id_cours_donne; ok := (nb >= 1);
  comptes := comptes || text 'Prof B'; noms := noms || text 'voit ses steps'; oks := oks || ok;
  select count(*) into nb from public.cours_eleves where cours_id = id_cours_donne and eleve <> prof_b; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'voit seulement sa propre présence'; oks := oks || ok;
  update public.cours set salle = 'x' where id = id_cours_donne; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas le modifier'; oks := oks || ok;
  begin insert into public.cours_eleves (cours_id, eleve) values (id_cours_donne, eleve2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas y cocher une élève'; oks := oks || ok;
  begin insert into public.notes_cours (cours_id, notes) values (id_cours_donne, '__test__ note prof B'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof B'; noms := noms || text 'écrit sa note sur ce cours'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_cours_donne and personne = prof_a; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne voit pas la note de la prof A'; oks := oks || ok;

  reset role;
  -- =================== PROF ÉLÈVE : la prof A décoche la prof B ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  delete from public.cours_eleves where cours_id = id_cours_donne and eleve = prof_b; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'décoche la prof B'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_cours_donne and personne = prof_b; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne voit pas la note de la prof B'; oks := oks || ok;

  reset role;
  -- =================== PROF ÉLÈVE : prof B après le retrait ===================
  perform set_config('request.jwt.claim.sub', prof_b::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_b, 'role', 'authenticated', 'session_id', s_prof_b)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id = id_cours_donne; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne voit plus le cours de la prof A'; oks := oks || ok;

  reset role;
  -- =================== COURS À VALIDER : Emma envoie deux cours suivis à la prof A (script 18) ===================
  perform set_config('request.jwt.claim.sub', emma::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', emma, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  insert into public.cours (jour, titre, programme, proposee_a) values (current_date, '__test__ proposé', '__test__ DCS', prof_a) returning id, proposee_a::text into id_propose, txt; ok := (txt = prof_a::text);
  comptes := comptes || text 'Emma'; noms := noms || text 'note un cours suivi avec la prof A : il lui est envoyé'; oks := oks || ok;
  begin insert into public.cours_steps (cours_id, step_id) values (id_propose, id_step_a), (id_propose, id_prive_emma); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'y met un step commun et un de ses steps privés'; oks := oks || ok;
  begin insert into public.notes_cours (cours_id, notes) values (id_propose, '__test__ note Emma'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'y écrit ses notes'; oks := oks || ok;
  begin insert into public.cours_invites (cours_id, personne) values (id_propose, eleve1); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'y invite l''élève 1 (5h)'; oks := oks || ok;
  insert into public.cours (jour, titre, proposee_a) values (current_date, '__test__ proposé 2', prof_a) returning id, proposee_a::text into id_propose2, txt; ok := (txt = prof_a::text);
  comptes := comptes || text 'Emma'; noms := noms || text 'envoie un 2e cours à la prof A'; oks := oks || ok;
  insert into public.cours (jour, titre, proposee_a) values (current_date, '__test__ proposé élève', eleve1) returning proposee_a::text into txt; ok := txt is null;
  comptes := comptes || text 'Emma'; noms := noms || text 'ne peut pas envoyer un cours à une élève (la base l''enlève)'; oks := oks || ok;

  reset role;
  -- =================== COURS À VALIDER : prof B ===================
  perform set_config('request.jwt.claim.sub', prof_b::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_b, 'role', 'authenticated', 'session_id', s_prof_b)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id in (id_propose, id_propose2); ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne voit pas les cours envoyés à la prof A'; oks := oks || ok;
  begin perform public.valider_cours(id_propose); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas les valider'; oks := oks || ok;
  begin perform public.refuser_cours(id_propose2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas répondre « Pas mon cours »'; oks := oks || ok;
  insert into public.cours (jour, titre, proposee_a) values (current_date, '__test__ proposé par B', prof_a) returning proposee_a::text into txt; ok := txt is null;
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas envoyer un cours à la prof A (la base l''enlève)'; oks := oks || ok;

  reset role;
  -- =================== COURS À VALIDER : élève 1 ===================
  perform set_config('request.jwt.claim.sub', eleve1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve1, 'role', 'authenticated', 'session_id', s_eleve1)::text, true);
  set local role authenticated;
  insert into public.cours (jour, titre, proposee_a) values (current_date, '__test__ proposé par E1', prof_a) returning proposee_a::text into txt; ok := txt is null;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas envoyer un cours à la prof A (la base l''enlève)'; oks := oks || ok;
  begin perform public.valider_cours(id_propose); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 1'; noms := noms || text 'ne peut pas valider un cours'; oks := oks || ok;

  reset role;
  -- =================== COURS À VALIDER : prof A ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id in (id_propose, id_propose2); ok := (nb = 2);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit les 2 cours qu''Emma lui a envoyés'; oks := oks || ok;
  select count(*) into nb from public.cours_steps where cours_id = id_propose; ok := (nb = 1);
  comptes := comptes || text 'Prof A'; noms := noms || text 'voit le step commun du cours, pas le step privé d''Emma'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_propose; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne voit pas les notes d''Emma'; oks := oks || ok;
  update public.cours set salle = 'x' where id = id_propose; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne peut pas modifier le cours avant de le valider'; oks := oks || ok;
  begin perform public.valider_cours(id_propose); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'valide le 1er cours'; oks := oks || ok;
  select id, programme into id_tmp, txt from public.cours where titre = '__test__ proposé' and type = 'donne' and personne = prof_a; select count(*) into nb from public.cours_steps where cours_id = id_tmp; ok := id_tmp is not null and txt = '__test__ DCS' and nb = 1; select count(*) into nb from public.cours_eleves where cours_id = id_tmp and eleve = emma; ok := ok and nb = 1; select count(*) into nb from public.cours_eleves where cours_id = id_tmp and eleve = eleve1; ok := ok and nb = 1;
  comptes := comptes || text 'Prof A'; noms := noms || text 'il devient son cours donné (programme gardé), sans le step privé, Emma et son invitée présentes'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_propose; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'l''ancien cours suivi d''Emma n''existe plus'; oks := oks || ok;
  begin perform public.refuser_cours(id_propose2); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'répond « Pas mon cours » au 2e'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_propose2; ok := (nb = 0); begin perform public.valider_cours(id_propose2); ok := false; exception when others then ok := ok and true; end;
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne le voit plus et ne peut plus le valider'; oks := oks || ok;

  reset role;
  -- =================== COURS À VALIDER : Emma après les réponses ===================
  perform set_config('request.jwt.claim.sub', emma::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', emma, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  select count(*) into nb from public.notes_cours n join public.cours c on c.id = n.cours_id where c.titre = '__test__ proposé' and c.type = 'donne' and n.personne = emma; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'retrouve ses notes sur le cours validé'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_propose2 and personne = emma and proposition_refusee and proposee_a is null; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'garde le 2e cours, marqué « Pas mon cours »'; oks := oks || ok;

  reset role;
  -- =================== INVITATIONS : Emma invite à un de ses cours suivis (5h) ===================
  perform set_config('request.jwt.claim.sub', emma::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', emma, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  insert into public.cours (jour, titre) values (current_date, '__test__ suivi avec invitées') returning id into id_invite; insert into public.cours_steps (cours_id, step_id) values (id_invite, id_step_a), (id_invite, id_prive_emma); ok := true;
  comptes := comptes || text 'Emma'; noms := noms || text 'note un cours suivi avec un step commun et un de ses steps privés'; oks := oks || ok;
  begin insert into public.cours_invites (cours_id, personne) values (id_invite, eleve2), (id_invite, prof_b); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'invite l''élève 2 et la prof B'; oks := oks || ok;
  select count(*) into nb from public.cours_invites where cours_id = id_invite and prenom_invitant is not null; ok := (nb = 2);
  comptes := comptes || text 'Emma'; noms := noms || text 'le prénom de l''invitante est rempli par la base'; oks := oks || ok;
  begin insert into public.cours_invites (cours_id, personne) values (id_invite, emma); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'ne peut pas s''inviter elle-même'; oks := oks || ok;
  begin insert into public.cours_invites (cours_id, personne) values (id_journal_a, eleve2); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Emma'; noms := noms || text 'ne peut pas inviter à un cours qui n''est pas à elle'; oks := oks || ok;

  reset role;
  -- =================== INVITATIONS : élève 2 invitée ===================
  perform set_config('request.jwt.claim.sub', eleve2::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve2, 'role', 'authenticated', 'session_id', s_eleve2)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id = id_invite; ok := (nb = 1);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'voit le cours où elle est invitée'; oks := oks || ok;
  select count(*) into nb from public.cours_steps cs where cs.cours_id = id_invite and (cs.step_id is null or cs.step_id = id_prive_emma or cs.step_id not in (select id from public.steps)); ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne voit dans ce cours aucun step qu''elle ne voit pas déjà (ni le step privé d''Emma)'; oks := oks || ok;
  select count(*) into nb from public.steps where id = id_prive_emma; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne voit pas le step privé d''Emma'; oks := oks || ok;
  update public.cours set salle = 'x' where id = id_invite; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne peut pas modifier le cours'; oks := oks || ok;
  select count(*) into nb from public.cours_invites where cours_id = id_invite and personne <> eleve2; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne voit pas les autres invitées'; oks := oks || ok;
  begin insert into public.cours_invites (cours_id, personne) values (id_invite, eleve1); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne peut pas inviter quelqu''un d''autre'; oks := oks || ok;
  begin insert into public.notes_cours (cours_id, notes) values (id_invite, '__test__ note élève 2'); ok := true; exception when others then ok := false; end;
  comptes := comptes || text 'Élève 2'; noms := noms || text 'écrit sa note sur ce cours'; oks := oks || ok;
  insert into public.cours (jour, titre) values (current_date, '__test__ suivi E2') returning id into id_tmp; begin insert into public.cours_invites (cours_id, personne) values (id_tmp, eleve1); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne peut pas inviter à son propre cours suivi'; oks := oks || ok;
  delete from public.cours_invites where cours_id = id_invite and personne = eleve2; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'se retire du cours'; oks := oks || ok;
  select count(*) into nb from public.cours where id = id_invite; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'ne le voit plus'; oks := oks || ok;

  reset role;
  -- =================== INVITATIONS : prof B invitée ===================
  perform set_config('request.jwt.claim.sub', prof_b::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_b, 'role', 'authenticated', 'session_id', s_prof_b)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id = id_invite; ok := (nb = 1);
  comptes := comptes || text 'Prof B'; noms := noms || text 'voit le cours où elle est invitée'; oks := oks || ok;
  delete from public.cours_invites where cours_id = id_invite and personne <> prof_b; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas retirer quelqu''un d''autre'; oks := oks || ok;
  update public.cours set salle = 'x' where id = id_invite; get diagnostics nb = row_count; ok := (nb = 0);
  comptes := comptes || text 'Prof B'; noms := noms || text 'ne peut pas modifier le cours'; oks := oks || ok;

  reset role;
  -- =================== INVITATIONS : prof A pas invitée ===================
  perform set_config('request.jwt.claim.sub', prof_a::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', prof_a, 'role', 'authenticated', 'session_id', s_prof_a)::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours where id = id_invite; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne voit pas le cours'; oks := oks || ok;
  select count(*) into nb from public.cours_invites where cours_id = id_invite; ok := (nb = 0);
  comptes := comptes || text 'Prof A'; noms := noms || text 'ne voit pas ses invitations'; oks := oks || ok;

  reset role;
  -- =================== INVITATIONS : Emma ensuite ===================
  perform set_config('request.jwt.claim.sub', emma::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', emma, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  select count(*) into nb from public.cours_invites where cours_id = id_invite; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'voit ses invitées restantes (la prof B)'; oks := oks || ok;
  select count(*) into nb from public.notes_cours where cours_id = id_invite and personne = eleve2; ok := (nb = 0);
  comptes := comptes || text 'Emma'; noms := noms || text 'ne voit pas la note de l''élève 2'; oks := oks || ok;
  delete from public.cours_invites where cours_id = id_invite and personne = prof_b; get diagnostics nb = row_count; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'retire la prof B'; oks := oks || ok;

  reset role;
  -- =================== APPAREILS : élève 2 sur un appareil non enregistré ===================
  perform set_config('request.jwt.claim.sub', eleve2::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve2, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  select count(*) into nb from public.lexique where id = id_lex; ok := (nb = 0);
  comptes := comptes || text 'Élève 2'; noms := noms || text 'sur un appareil non enregistré, ne voit rien (même pas le lexique)'; oks := oks || ok;
  select role into txt from public.mon_profil(); ok := (txt = 'eleve');
  comptes := comptes || text 'Élève 2'; noms := noms || text 'son profil reste lisible (pour que l''appli enregistre l''appareil)'; oks := oks || ok;

  reset role;
  -- =================== APPAREILS : élève 1 sur son appareil enregistré ===================
  perform set_config('request.jwt.claim.sub', eleve1::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', eleve1, 'role', 'authenticated', 'session_id', s_eleve1)::text, true);
  set local role authenticated;
  select public.enregistrer_appareil('Test') into txt; ok := (txt = 'ok');
  comptes := comptes || text 'Élève 1'; noms := noms || text 'enregistrer son appareil déjà connu répond « ok »'; oks := oks || ok;
  perform public.liberer_appareil(); select count(*) into nb from public.lexique where id = id_lex; ok := (nb = 0);
  comptes := comptes || text 'Élève 1'; noms := noms || text 'se déconnecte : la place est libérée, elle ne voit plus rien'; oks := oks || ok;

  reset role;
  -- =================== APPAREILS : Emma sur un appareil non enregistré ===================
  perform set_config('request.jwt.claim.sub', emma::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', emma, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  select count(*) into nb from public.lexique where id = id_lex; ok := (nb = 1);
  comptes := comptes || text 'Emma'; noms := noms || text 'n''a pas besoin d''appareil enregistré'; oks := oks || ok;

  reset role;
  -- =================== COMPTE SANS RÔLE ===================
  perform set_config('request.jwt.claim.sub', inconnu::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', inconnu, 'role', 'authenticated', 'session_id', gen_random_uuid())::text, true);
  set local role authenticated;
  select (select count(*) from public.steps) + (select count(*) from public.lexique) + (select count(*) from public.cours) + (select count(*) from public.createurs) into nb; ok := (nb = 0);
  comptes := comptes || text 'Sans rôle'; noms := noms || text 'ne voit rien'; oks := oks || ok;
  begin insert into public.lexique (terme, definition) values ('__test__ inconnu', 'x'); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Sans rôle'; noms := noms || text 'ne peut rien ajouter'; oks := oks || ok;
  select count(*) into nb from public.mon_profil(); ok := (nb = 0);
  comptes := comptes || text 'Sans rôle'; noms := noms || text 'n''a pas de profil'; oks := oks || ok;
  begin insert into public.cours (jour, titre) values (current_date, '__test__ cours inconnu'); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Sans rôle'; noms := noms || text 'ne peut pas créer de cours'; oks := oks || ok;

  reset role;
  -- =================== VISITEUR NON CONNECTÉ ===================
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
  begin perform 1 from public.steps limit 1; ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Visiteur'; noms := noms || text 'ne lit pas les steps'; oks := oks || ok;
  begin perform 1 from public.mon_profil(); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Visiteur'; noms := noms || text 'ne peut pas appeler mon_profil()'; oks := oks || ok;
  begin perform 1 from public.liste_membres(); ok := false; exception when others then ok := true; end;
  comptes := comptes || text 'Visiteur'; noms := noms || text 'ne peut pas lire la liste des membres'; oks := oks || ok;

  reset role;
  perform set_config('request.jwt.claims', '{}', true);
  perform set_config('request.jwt.claim.sub', '', true);

  -- ---------- Nettoyage ----------
  delete from public.cours where titre like '__test__%';
  delete from public.steps where nom like '__test__%';
  delete from public.lexique where id = id_lex or terme like '__test__%';
  delete from public.histoire where id = id_hist;
  delete from public.lieux where nom like '__test__%';
  delete from public.createurs where nom like '__test__%';
  delete from prive.appareils where session_id in (s_prof_a, s_prof_b, s_eleve1, s_eleve2);

  for i in 1 .. array_length(noms, 1) loop
    insert into resultats values (i, comptes[i], noms[i], oks[i]);
  end loop;
end $$;

select n, compte, test, ok from resultats
union all
select 999, 'TOTAL', count(*) filter (where ok) || ' / ' || count(*) || ' réussis', bool_and(ok) from resultats
order by n;
