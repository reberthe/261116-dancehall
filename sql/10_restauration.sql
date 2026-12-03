-- 10_restauration.sql
-- Remet en place une sauvegarde faite avec 09_sauvegarde.sql. À n'utiliser qu'en cas de perte des données.
-- Avant : les scripts 01 à 15 doivent avoir été lancés (les tables existent) et les tables doivent être VIDES
-- (le script s'arrête sinon : il n'écrase jamais rien). Les comptes (Authentication → Users) doivent exister :
-- un rôle dont le compte n'existe plus est ignoré, ainsi que ses steps privés, ses présences et ses notes.
-- Accepte les sauvegardes version 2 (depuis le script 13) et version 1 (avant) : dans une version 1,
-- editrice devient prof, lectrice devient eleve, et les notes des cours passent dans notes_cours.
--
-- Mode d'emploi : remplacer la ligne COLLER_ICI par tout le contenu du fichier de sauvegarde, puis Run.
-- Tout se fait d'un bloc : en cas d'erreur, rien n'est écrit.

do $restauration$
declare
  d jsonb := $sauvegarde$
COLLER_ICI
$sauvegarde$::jsonb;
  t text;
  tables text[] := array['lieux', 'createurs', 'membres_crew', 'steps', 'lexique', 'histoire', 'histoire_createurs',
                         'perso_steps', 'cours', 'cours_steps', 'cours_eleves', 'cours_createurs', 'notes_cours', 'acces_steps', 'modifications'];
  n int;
begin
  if d->>'version' not in ('1', '2') then raise exception 'Ce texte n''est pas une sauvegarde de Riddim (version 1 ou 2).'; end if;
  foreach t in array tables loop
    execute format('select count(*) from public.%I', t) into n;
    if n > 0 then raise exception 'La table % n''est pas vide : restauration annulée.', t; end if;
  end loop;

  -- Pendant la restauration, les déclencheurs (dates, « modifié par »…) sont coupés : on garde les valeurs d'origine
  foreach t in array tables loop
    execute format('alter table public.%I disable trigger user', t);
  end loop;

  -- Les membres d'abord (steps privés, présences et notes en dépendent)
  insert into prive.membres
    select m.id, case m.role when 'editrice' then 'prof' when 'lectrice' then 'eleve' else m.role end, m.prenom
    from jsonb_populate_recordset(null::prive.membres, d->'membres') m
    where exists (select 1 from auth.users u where u.id = m.id)
    on conflict (id) do update set role = excluded.role, prenom = excluded.prenom;

  -- Dans l'ordre des liens : villes avant quartiers, créateurs avant steps, etc.
  insert into public.lieux overriding system value
    select * from jsonb_populate_recordset(null::public.lieux, d->'lieux') order by (type = 'quartier'), id;
  insert into public.createurs overriding system value select * from jsonb_populate_recordset(null::public.createurs, d->'createurs');
  insert into public.membres_crew select * from jsonb_populate_recordset(null::public.membres_crew, d->'membres_crew');
  insert into public.sous_categories select * from jsonb_populate_recordset(null::public.sous_categories, d->'sous_categories')
    on conflict (cle) do nothing;
  insert into public.steps overriding system value
    select * from jsonb_populate_recordset(null::public.steps, d->'steps') s
    where s.proprietaire is null or exists (select 1 from prive.membres m where m.id = s.proprietaire);
  insert into public.lexique overriding system value select * from jsonb_populate_recordset(null::public.lexique, d->'lexique');
  insert into public.histoire overriding system value select * from jsonb_populate_recordset(null::public.histoire, d->'histoire');
  insert into public.histoire_createurs select * from jsonb_populate_recordset(null::public.histoire_createurs, d->'histoire_createurs');
  -- (valeurs par défaut pour les colonnes qu'une ancienne sauvegarde n'a pas encore)
  insert into public.perso_steps
    select p.* from jsonb_array_elements(d->'perso_steps') x,
      jsonb_populate_record(null::public.perso_steps, '{"dans_biblio": false, "a_travailler": false}'::jsonb || x) p
    where exists (select 1 from public.steps s where s.id = p.step_id);
  insert into public.cours overriding system value
    select c.* from jsonb_array_elements(d->'cours') x, jsonb_populate_record(null::public.cours, '{"type": "perso", "proposition_refusee": false}'::jsonb || x) c;
  insert into public.cours_steps overriding system value
    select c.* from jsonb_populate_recordset(null::public.cours_steps, d->'cours_steps') c
    where c.step_id is null or exists (select 1 from public.steps s where s.id = c.step_id);
  insert into public.cours_eleves
    select c.* from jsonb_populate_recordset(null::public.cours_eleves, d->'cours_eleves') c
    where exists (select 1 from prive.membres m where m.id = c.eleve);
  insert into public.cours_createurs select * from jsonb_populate_recordset(null::public.cours_createurs, d->'cours_createurs');
  if to_regclass('public.cours_invites') is not null then   -- (5h)
    execute $i$insert into public.cours_invites
      select x.* from jsonb_populate_recordset(null::public.cours_invites, coalesce($1->'cours_invites', '[]')) x
      where exists (select 1 from prive.membres m where m.id = x.personne)$i$ using d;
  end if;
  insert into public.notes_cours
    select x.* from jsonb_populate_recordset(null::public.notes_cours, d->'notes_cours') x
    where exists (select 1 from prive.membres m where m.id = x.personne);
  insert into public.acces_steps
    select a.* from jsonb_populate_recordset(null::public.acces_steps, coalesce(d->'acces_steps', '[]')) a
    where exists (select 1 from public.steps s where s.id = a.step_id)
      and exists (select 1 from prive.membres m where m.id = a.eleve)
      and exists (select 1 from prive.membres m where m.id = a.donne_par);
  if d->>'version' = '1' then   -- avant le script 13 : les notes étaient dans le cours
    insert into public.notes_cours (personne, cours_id, notes, modifie_le)
      select (c->>'personne')::uuid, (c->>'id')::bigint, c->>'notes', (c->>'modifie_le')::timestamptz
      from jsonb_array_elements(d->'cours') c
      where coalesce(trim(c->>'notes'), '') <> '' and exists (select 1 from prive.membres m where m.id = (c->>'personne')::uuid);
  end if;
  insert into public.modifications select * from jsonb_populate_recordset(null::public.modifications, d->'modifications');

  foreach t in array tables loop
    execute format('alter table public.%I enable trigger user', t);
  end loop;

  -- Les compteurs des identifiants repartent après le plus grand identifiant restauré
  foreach t in array array['lieux', 'createurs', 'steps', 'lexique', 'histoire', 'cours', 'cours_steps'] loop
    execute format('select setval(pg_get_serial_sequence(%L, ''id''), coalesce((select max(id) from public.%I), 0) + 1, false)', 'public.' || t, t);
  end loop;
end $restauration$;

-- Vérification : à comparer avec la sauvegarde
select 'ok : ' || (select count(*) from public.steps) || ' steps, ' || (select count(*) from public.createurs) || ' créateurs, '
  || (select count(*) from public.cours) || ' cours, ' || (select count(*) from prive.membres) || ' membres' as resultat;
