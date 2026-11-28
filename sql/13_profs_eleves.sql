-- 13_profs_eleves.sql
-- Profs et élèves : le cours donné par une prof ouvre l'accès aux connaissances.
-- À lancer dans Supabase → SQL Editor, APRÈS une sauvegarde (09_sauvegarde.sql) et juste avant de publier l'appli 5a.
-- Rejouable sans erreur. Si on relance un script plus ancien (02, 03, 06, 11…), relancer ensuite 13, 14 puis 15.
--
-- 3 rôles :
--   admin = Emma   : tout (sauf les steps privés et les bibliothèques des autres)
--   prof           : voit toute la base commune, ajoute et modifie (ne supprime pas), donne des cours
--   eleve          : voit seulement ce qui vient des cours où elle était + ses steps privés ; Lexique, Histoire et lieux pour toutes
--
-- ⚠️ Reprise faite UNE seule fois (notée dans prive.reprises) :
--   • editrice → prof, lectrice → eleve
--   • les bibliothèques et les cours des élèves sont EFFACÉS (choix d'Emma, 27/11/2026)
--   • les notes des cours passent dans notes_cours (privées pour chacune)

-- =================== 1. Rôles ===================
alter table prive.membres drop constraint if exists membres_role_check;
update prive.membres set role = 'prof' where role = 'editrice';
update prive.membres set role = 'eleve' where role = 'lectrice';
alter table prive.membres add constraint membres_role_check check (role in ('admin', 'prof', 'eleve'));

-- « Éditrice » = admin ou prof (nom gardé : les règles des scripts 02 et 03 l'utilisent)
create or replace function prive.est_editrice()
returns boolean language sql stable set search_path = '' as $$
  select coalesce(prive.role_actuel() in ('admin', 'prof'), false);
$$;

-- =================== 2. Nouvelles colonnes et tables ===================
-- Steps privés : proprietaire rempli = visible seulement par elle ; créateur en texte libre si pas dans la liste
alter table public.steps add column if not exists proprietaire uuid references prive.membres (id) on delete cascade;
alter table public.steps add column if not exists createur_texte text;
alter table public.steps drop constraint if exists steps_createur_texte_check;
alter table public.steps add constraint steps_createur_texte_check check (length(createur_texte) <= 80);

-- Noms uniques : parmi les steps communs, et parmi les steps privés de chacune (un step privé peut porter le nom d'un commun)
drop index if exists public.steps_nom_unique;
create unique index if not exists steps_nom_unique_commun on public.steps (lower(nom)) where proprietaire is null;
create unique index if not exists steps_nom_unique_prive on public.steps (proprietaire, lower(nom)) where proprietaire is not null;

-- Cours : perso (journal, pour soi) ou donné (par une prof, avec des élèves présentes) ; un titre facultatif
alter table public.cours add column if not exists type text not null default 'perso';
alter table public.cours drop constraint if exists cours_type_check;
alter table public.cours add constraint cours_type_check check (type in ('perso', 'donne'));
alter table public.cours add column if not exists titre text;
alter table public.cours drop constraint if exists cours_titre_check;
alter table public.cours add constraint cours_titre_check check (length(titre) <= 80);

-- Élèves présentes à un cours donné
create table if not exists public.cours_eleves (
  cours_id bigint not null references public.cours (id) on delete cascade,
  eleve uuid not null references prive.membres (id) on delete cascade,
  primary key (cours_id, eleve)
);
create index if not exists cours_eleves_eleve on public.cours_eleves (eleve);

-- Créateurs abordés pendant un cours
create table if not exists public.cours_createurs (
  cours_id bigint not null references public.cours (id) on delete cascade,
  createur_id bigint not null references public.createurs (id) on delete cascade,
  primary key (cours_id, createur_id)
);

-- Notes sur un cours : privées pour chacune (la prof sur son cours, l'élève sur un cours suivi)
create table if not exists public.notes_cours (
  personne uuid not null default auth.uid(),
  cours_id bigint not null references public.cours (id) on delete cascade,
  notes text not null check (length(notes) <= 3000),
  modifie_le timestamptz not null default now(),
  primary key (personne, cours_id)
);
drop trigger if exists dates on public.notes_cours;
create trigger dates before insert or update on public.notes_cours for each row execute function prive.date_modif_perso();

-- Prénom de la prof sur un cours donné (les élèves ne lisent pas la liste des membres)
create or replace function prive.prof_du_cours()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.type = 'donne' then
    new.prof_texte := (select prenom from prive.membres where id = new.personne);
    new.prof_createur_id := null;
  end if;
  return new;
end $$;
revoke execute on function prive.prof_du_cours() from public, anon, authenticated;
drop trigger if exists prof_du_cours on public.cours;
create trigger prof_du_cours before insert or update on public.cours for each row execute function prive.prof_du_cours();
-- (les déclencheurs s'enchaînent par ordre alphabétique : « dates » remplit personne avant « prof_du_cours »)

-- =================== 3. Reprise (une seule fois) ===================
create table if not exists prive.reprises (nom text primary key, faite_le timestamptz not null default now(), lignes int);
revoke all on prive.reprises from public, anon, authenticated;

do $$
declare n int := 0; k int;
begin
  insert into prive.reprises (nom) values ('profs_eleves') on conflict (nom) do nothing;
  if not found then return; end if;   -- déjà faite : on ne touche plus aux données des élèves

  -- Les notes des cours passent dans notes_cours
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'cours' and column_name = 'notes') then
    execute 'insert into public.notes_cours (personne, cours_id, notes)
             select personne, id, notes from public.cours where notes is not null and length(trim(notes)) > 0
             on conflict do nothing';
  end if;

  -- Bibliothèques et cours des élèves : effacés
  delete from public.perso_steps where personne in (select id from prive.membres where role = 'eleve');
  get diagnostics k = row_count; n := n + k;
  delete from public.cours where personne in (select id from prive.membres where role = 'eleve');
  get diagnostics k = row_count; n := n + k;
  update prive.reprises set lignes = n where nom = 'profs_eleves';
end $$;

-- La colonne notes de cours n'existe plus (sinon les élèves la liraient sur un cours donné)
alter table public.cours drop column if exists notes;

-- =================== 4. Ce que chacune peut voir ===================
-- Ces fonctions lisent les tables sans les règles (security definer) : elles ne renvoient que ce qui concerne la personne connectée.

-- Cours donnés où je suis présente
create or replace function prive.mes_cours_suivis()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select ce.cours_id from public.cours_eleves ce join public.cours c on c.id = ce.cours_id
  where ce.eleve = auth.uid() and c.type = 'donne';
$$;

-- Steps communs partagés avec moi par ces cours
create or replace function prive.steps_partages()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select cs.step_id from public.cours_steps cs join public.steps s on s.id = cs.step_id
  where s.proprietaire is null and cs.cours_id in (select prive.mes_cours_suivis());
$$;

-- Créateurs de ces steps + créateurs abordés dans ces cours
create or replace function prive.createurs_partages()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select s.createur_id from public.steps s where s.createur_id is not null and s.id in (select prive.steps_partages())
  union
  select cc.createur_id from public.cours_createurs cc where cc.cours_id in (select prive.mes_cours_suivis());
$$;

-- Tous les steps que je vois : communs (admin et profs), mes steps privés, les steps partagés
create or replace function prive.steps_visibles()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select id from public.steps where proprietaire is null and prive.est_editrice()
  union select id from public.steps where proprietaire = auth.uid()
  union select prive.steps_partages();
$$;

-- Tous les créateurs que je vois
create or replace function prive.createurs_visibles()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select id from public.createurs where prive.est_editrice()
  union select prive.createurs_partages();
$$;

-- Cours que je peux modifier : les miens ; Emma aussi les cours donnés des profs
create or replace function prive.cours_modifiables()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select id from public.cours where personne = auth.uid() or (type = 'donne' and prive.est_admin());
$$;

-- Cours donnés dont je gère les présences
create or replace function prive.cours_que_je_gere()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select id from public.cours where type = 'donne' and prive.est_editrice() and (personne = auth.uid() or prive.est_admin());
$$;

revoke execute on function prive.mes_cours_suivis(), prive.steps_partages(), prive.createurs_partages(), prive.steps_visibles(),
  prive.createurs_visibles(), prive.cours_modifiables(), prive.cours_que_je_gere() from public, anon;
grant execute on function prive.mes_cours_suivis(), prive.steps_partages(), prive.createurs_partages(), prive.steps_visibles(),
  prive.createurs_visibles(), prive.cours_modifiables(), prive.cours_que_je_gere() to authenticated;

-- Pour les présences : la liste des membres (prénom et rôle), seulement pour Emma et les profs
create or replace function public.liste_membres()
returns table (id uuid, prenom text, role text) language sql stable security definer set search_path = '' as $$
  select m.id, m.prenom, m.role from prive.membres m where prive.est_editrice() order by m.prenom;
$$;
revoke execute on function public.liste_membres() from public, anon;
grant execute on function public.liste_membres() to authenticated;

-- « Modifié par » : jamais pour un step privé (sinon les profs sauraient qu'il existe)
create or replace function prive.noter_modification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    delete from public.modifications where table_nom = tg_table_name and fiche_id = old.id;
    return old;
  end if;
  if auth.uid() is not null and (to_jsonb(new) ->> 'proprietaire') is null then
    insert into public.modifications (table_nom, fiche_id, modifie_par, prenom, modifie_le)
    values (tg_table_name, new.id, auth.uid(), (select prenom from prive.membres where id = auth.uid()), now())
    on conflict (table_nom, fiche_id) do update
      set modifie_par = excluded.modifie_par, prenom = excluded.prenom, modifie_le = excluded.modifie_le;
  end if;
  return new;
end $$;
revoke execute on function prive.noter_modification() from public, anon, authenticated;

-- =================== 5. Règles d'accès (RLS) ===================
alter table public.cours_eleves enable row level security;
alter table public.cours_createurs enable row level security;
alter table public.notes_cours enable row level security;

-- Steps : communs (admin et profs) + mes steps privés + steps partagés par mes cours
drop policy if exists "lecture" on public.steps;
create policy "lecture" on public.steps for select to authenticated using (
  (select prive.est_membre()) and (
    (proprietaire is null and (select prive.est_editrice()))
    or proprietaire = (select auth.uid())
    or id in (select prive.steps_partages())));
drop policy if exists "ajout" on public.steps;
create policy "ajout" on public.steps for insert to authenticated with check (
  (select prive.est_membre()) and (
    (proprietaire is null and (select prive.est_editrice()))
    or (proprietaire = (select auth.uid()) and (createur_id is null or createur_id in (select prive.createurs_visibles())))));
drop policy if exists "modification" on public.steps;
create policy "modification" on public.steps for update to authenticated
  using ((select prive.est_membre()) and ((proprietaire is null and (select prive.est_editrice())) or proprietaire = (select auth.uid())))
  with check ((select prive.est_membre()) and (
    (proprietaire is null and (select prive.est_editrice()))
    or (proprietaire = (select auth.uid()) and (createur_id is null or createur_id in (select prive.createurs_visibles())))));
drop policy if exists "suppression" on public.steps;
create policy "suppression" on public.steps for delete to authenticated using (
  (select prive.est_membre()) and ((proprietaire is null and (select prive.est_admin())) or proprietaire = (select auth.uid())));

-- Créateurs, membres des crews, créateurs d'une fiche d'histoire : en plus de la lecture des profs (script 02), ce qui est partagé
drop policy if exists "lecture eleve" on public.createurs;
create policy "lecture eleve" on public.createurs for select to authenticated using (
  (select prive.est_membre()) and id in (select prive.createurs_partages()));
drop policy if exists "lecture eleve" on public.membres_crew;
create policy "lecture eleve" on public.membres_crew for select to authenticated using (
  (select prive.est_membre()) and crew_id in (select prive.createurs_partages()) and personne_id in (select prive.createurs_partages()));
drop policy if exists "lecture eleve" on public.histoire_createurs;
create policy "lecture eleve" on public.histoire_createurs for select to authenticated using (
  (select prive.est_membre()) and createur_id in (select prive.createurs_partages()));

-- Bibliothèque perso : mes lignes, seulement pour des steps que je vois
drop policy if exists "a moi" on public.perso_steps;
create policy "a moi" on public.perso_steps for all to authenticated
  using ((select prive.est_membre()) and personne = (select auth.uid()))
  with check ((select prive.est_membre()) and personne = (select auth.uid()) and step_id in (select prive.steps_visibles()));

-- Cours : les miens (cours donné réservé aux profs) ; Emma gère aussi les cours donnés ; l'élève lit les cours où elle était
drop policy if exists "a moi" on public.cours;
create policy "a moi" on public.cours for all to authenticated
  using ((select prive.est_membre()) and personne = (select auth.uid()))
  with check ((select prive.est_membre()) and personne = (select auth.uid()) and (type = 'perso' or (select prive.est_editrice())));
drop policy if exists "admin cours donnes" on public.cours;
create policy "admin cours donnes" on public.cours for all to authenticated
  using ((select prive.est_admin()) and type = 'donne')
  with check ((select prive.est_admin()) and type = 'donne');
drop policy if exists "lecture eleve" on public.cours;
create policy "lecture eleve" on public.cours for select to authenticated using (
  (select prive.est_membre()) and id in (select prive.mes_cours_suivis()));

-- Steps d'un cours : la propriétaire (ou Emma pour un cours donné) ajoute des steps qu'elle voit ; l'élève présente les lit
drop policy if exists "a moi" on public.cours_steps;
create policy "a moi" on public.cours_steps for all to authenticated
  using ((select prive.est_membre()) and cours_id in (select prive.cours_modifiables()))
  with check ((select prive.est_membre()) and cours_id in (select prive.cours_modifiables())
              and step_id in (select prive.steps_visibles()));
drop policy if exists "lecture eleve" on public.cours_steps;
create policy "lecture eleve" on public.cours_steps for select to authenticated using (
  (select prive.est_membre()) and cours_id in (select prive.mes_cours_suivis()));

-- Créateurs abordés : pareil
drop policy if exists "a moi" on public.cours_createurs;
create policy "a moi" on public.cours_createurs for all to authenticated
  using ((select prive.est_membre()) and cours_id in (select prive.cours_modifiables()))
  with check ((select prive.est_membre()) and cours_id in (select prive.cours_que_je_gere())
              and createur_id in (select prive.createurs_visibles()));
drop policy if exists "lecture eleve" on public.cours_createurs;
create policy "lecture eleve" on public.cours_createurs for select to authenticated using (
  (select prive.est_membre()) and cours_id in (select prive.mes_cours_suivis()));

-- Présences : la prof de ce cours (ou Emma) coche et décoche ; l'élève voit seulement SA ligne (pas les autres présentes)
drop policy if exists "gestion" on public.cours_eleves;
create policy "gestion" on public.cours_eleves for all to authenticated
  using ((select prive.est_membre()) and cours_id in (select prive.cours_que_je_gere()))
  with check ((select prive.est_membre()) and cours_id in (select prive.cours_que_je_gere()));
drop policy if exists "ma presence" on public.cours_eleves;
create policy "ma presence" on public.cours_eleves for select to authenticated using (
  (select prive.est_membre()) and eleve = (select auth.uid()));

-- Notes sur un cours : les miennes, sur un cours à moi ou suivi
drop policy if exists "a moi" on public.notes_cours;
create policy "a moi" on public.notes_cours for all to authenticated
  using ((select prive.est_membre()) and personne = (select auth.uid()))
  with check ((select prive.est_membre()) and personne = (select auth.uid())
              and (cours_id in (select prive.cours_modifiables()) or cours_id in (select prive.mes_cours_suivis())));

-- Photos : en plus des profs (script 03), l'élève voit les photos des créateurs partagés avec elle
drop policy if exists "photos lecture eleve" on storage.objects;
create policy "photos lecture eleve" on storage.objects for select to authenticated using (
  bucket_id = 'photos' and (select prive.est_membre()) and name ~ '^createurs/[0-9]+\.jpg$'
  and substring(name from '^createurs/([0-9]+)\.jpg$')::bigint in (select prive.createurs_partages()));

-- =================== 6. Droits colonne par colonne ===================
revoke all on public.cours_eleves, public.cours_createurs, public.notes_cours from anon, authenticated;
grant select, delete on public.cours_eleves, public.cours_createurs, public.notes_cours to authenticated;
grant insert (cours_id, eleve) on public.cours_eleves to authenticated;
grant insert (cours_id, createur_id) on public.cours_createurs to authenticated;
grant insert (cours_id, notes), update (notes) on public.notes_cours to authenticated;

revoke insert, update on public.steps from authenticated;
grant insert (nom, autres_noms, createur_id, createur_texte, epoque, etiquette, annee, decomposition, chanson, liens,
              note_attribution, sources, a_verifier, sous_categorie, proprietaire),
      update (nom, autres_noms, createur_id, createur_texte, epoque, etiquette, annee, decomposition, chanson, liens,
              note_attribution, sources, a_verifier, sous_categorie) on public.steps to authenticated;

revoke insert, update on public.cours from authenticated;
grant insert (jour, type, titre, prof_texte, prof_createur_id, salle, lien_chore),
      update (jour, type, titre, prof_texte, prof_createur_id, salle, lien_chore) on public.cours to authenticated;

-- =================== 7. Vérification ===================
select 'reprise faite le ' || to_char(r.faite_le at time zone 'Europe/Brussels', 'DD/MM/YYYY HH24:MI')
       || ' : ' || coalesce(r.lignes, 0) || ' ligne(s) d''élèves effacée(s)' as resultat
from prive.reprises r where r.nom = 'profs_eleves'
union all
select role || ' : ' || string_agg(prenom, ', ' order by prenom) from prive.membres group by role
union all
select 'notes de cours gardées : ' || count(*) from public.notes_cours
union all
select 'règles sur ' || tablename || ' : ' || string_agg(policyname, ', ' order by policyname)
from pg_policies where schemaname = 'public' and tablename in ('steps', 'cours', 'cours_eleves', 'cours_steps', 'cours_createurs', 'notes_cours')
group by tablename;
