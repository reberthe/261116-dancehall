-- 15_acces_steps.sql
-- Donner accès à un step sans passer par un cours : Emma ou une prof coche des élèves dans la fiche du step.
-- L'élève voit alors le step (et la fiche de son créateur), comme un step de cours. « Partagé par Jade ».
-- Retirer : la prof qui a donné l'accès, ou Emma. Une élève ne peut ni donner ni retirer un accès.
-- À lancer dans Supabase → SQL Editor, APRÈS 13 et 14. Rejouable sans erreur.
-- Si on relance 13, relancer ensuite 14 puis 15 (13 remet le calcul des steps partagés sans les accès directs).

create table if not exists public.acces_steps (
  step_id bigint not null references public.steps (id) on delete cascade,
  eleve uuid not null references prive.membres (id) on delete cascade,
  donne_par uuid not null default auth.uid() references prive.membres (id) on delete cascade,
  prenom_donneur text,                 -- rempli par la base (les élèves ne lisent pas la liste des membres)
  donne_le timestamptz not null default now(),
  primary key (step_id, eleve)
);
create index if not exists acces_steps_eleve on public.acces_steps (eleve);

-- Qui donne et quand : toujours rempli par la base, jamais par l'appli
create or replace function prive.acces_donneur()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.donne_par := coalesce(auth.uid(), new.donne_par);
  new.prenom_donneur := (select prenom from prive.membres where id = new.donne_par);
  new.donne_le := now();
  return new;
end $$;
revoke execute on function prive.acces_donneur() from public, anon, authenticated;
drop trigger if exists donneur on public.acces_steps;
create trigger donneur before insert on public.acces_steps for each row execute function prive.acces_donneur();

-- Est-ce un compte élève ? (les profs ne lisent pas prive.membres directement)
create or replace function prive.est_compte_eleve(id_membre uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from prive.membres where id = id_membre and role = 'eleve');
$$;
revoke execute on function prive.est_compte_eleve(uuid) from public, anon;
grant execute on function prive.est_compte_eleve(uuid) to authenticated;

-- Steps partagés avec moi : par mes cours (script 13) ET par un accès direct
create or replace function prive.steps_partages()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select cs.step_id from public.cours_steps cs join public.steps s on s.id = cs.step_id
  where s.proprietaire is null and cs.cours_id in (select prive.mes_cours_suivis())
  union
  select a.step_id from public.acces_steps a join public.steps s on s.id = a.step_id
  where s.proprietaire is null and a.eleve = auth.uid();
$$;
revoke execute on function prive.steps_partages() from public, anon;
grant execute on function prive.steps_partages() to authenticated;

-- Règles d'accès
alter table public.acces_steps enable row level security;
drop policy if exists "lecture" on public.acces_steps;
create policy "lecture" on public.acces_steps for select to authenticated using (
  (select prive.est_editrice()) or ((select prive.est_membre()) and eleve = (select auth.uid())));
drop policy if exists "ajout" on public.acces_steps;
create policy "ajout" on public.acces_steps for insert to authenticated with check (
  (select prive.est_editrice()) and prive.est_compte_eleve(eleve)
  and exists (select 1 from public.steps s where s.id = step_id and s.proprietaire is null));
drop policy if exists "retrait" on public.acces_steps;
create policy "retrait" on public.acces_steps for delete to authenticated using (
  (select prive.est_editrice()) and (donne_par = (select auth.uid()) or (select prive.est_admin())));

revoke all on public.acces_steps from anon, authenticated;
grant select, delete on public.acces_steps to authenticated;
grant insert (step_id, eleve) on public.acces_steps to authenticated;

-- Vérification
select 'accès directs : ' || count(*) || ' (vide la première fois)' as resultat from public.acces_steps
union all
select 'règles : ' || string_agg(policyname, ', ' order by policyname) from pg_policies where schemaname = 'public' and tablename = 'acces_steps';
