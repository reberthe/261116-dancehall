-- 09_sauvegarde.sql
-- Sauvegarde de toute la base en un seul résultat (texte JSON), à lancer dans le SQL Editor, une fois par mois.
-- ⚠️ Le résultat contient tout, y compris les cours, les présences, les steps privés et la bibliothèque de chacune (profs et élèves), les prénoms et les rôles :
--    à garder sur l'ordi d'Emma (ex. sauvegarde_2026-12-01.json), JAMAIS sur GitHub.
-- Les photos (Storage) ne sont pas dedans : Supabase ne les sauvegarde pas non plus avec la base.
-- Ne modifie rien : on peut le lancer autant de fois qu'on veut.
-- Marche avant ET après le script 13 (version 1 avant, version 2 après) : les tables du script 13 sont lues seulement si elles existent.

-- Petit outil pour cette session seulement (pg_temp) : une table entière en JSON, ou [] si elle n'existe pas encore
create or replace function pg_temp.table_json(nom text, tri text) returns jsonb language plpgsql as $$
declare r jsonb;
begin
  if to_regclass('public.' || nom) is null then return '[]'::jsonb; end if;
  execute format('select coalesce(jsonb_agg(to_jsonb(t) order by %s), ''[]'') from public.%I t', tri, nom) into r;
  return r;
end $$;

select jsonb_build_object(
  'sauvegarde_le', now(),
  'version', case when to_regclass('public.notes_cours') is null then 1 else 2 end,
  'lieux',              (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.lieux t),
  'createurs',          (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.createurs t),
  'membres_crew',       (select coalesce(jsonb_agg(to_jsonb(t) order by t.crew_id, t.personne_id), '[]') from public.membres_crew t),
  'sous_categories',    (select coalesce(jsonb_agg(to_jsonb(t) order by t.ordre), '[]') from public.sous_categories t),
  'steps',              (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.steps t),
  'lexique',            (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.lexique t),
  'histoire',           (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.histoire t),
  'histoire_createurs', (select coalesce(jsonb_agg(to_jsonb(t) order by t.histoire_id, t.createur_id), '[]') from public.histoire_createurs t),
  'perso_steps',        (select coalesce(jsonb_agg(to_jsonb(t) order by t.personne, t.step_id), '[]') from public.perso_steps t),
  'cours',              (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.cours t),
  'cours_steps',        (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from public.cours_steps t),
  'cours_eleves',       pg_temp.table_json('cours_eleves', 't.cours_id, t.eleve'),
  'cours_createurs',    pg_temp.table_json('cours_createurs', 't.cours_id, t.createur_id'),
  'cours_invites',      pg_temp.table_json('cours_invites', 't.cours_id, t.personne'),
  'notes_cours',        pg_temp.table_json('notes_cours', 't.cours_id, t.personne'),
  'acces_steps',        pg_temp.table_json('acces_steps', 't.step_id, t.eleve'),
  'modifications',      (select coalesce(jsonb_agg(to_jsonb(t) order by t.table_nom, t.fiche_id), '[]') from public.modifications t),
  'membres',            (select coalesce(jsonb_agg(to_jsonb(t) order by t.id), '[]') from prive.membres t)
)::text as sauvegarde;
