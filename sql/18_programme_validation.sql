-- 18_programme_validation.sql — version 5g
-- 1. Le programme d'un cours (DCS, E&P, cours privé…), tapé à la main.
-- 2. Emma peut envoyer un de ses cours suivis à la prof qui l'a donné : la prof le valide (il devient son cours donné,
--    Emma y est cochée présente) ou répond « Pas mon cours » (il reste à Emma).
--    Seule Emma peut envoyer un cours ; seule la prof concernée peut répondre.
-- À lancer après 13, 14 et 15. Rejouable sans erreur.
-- ⚠️ Si on relance 13_profs_eleves.sql, relancer ensuite ce script (13 remet à zéro les droits d'écriture sur les cours).

-- =================== 1. Colonnes ===================
alter table public.cours add column if not exists programme text;
alter table public.cours drop constraint if exists cours_programme_check;
alter table public.cours add constraint cours_programme_check check (length(programme) <= 60);

alter table public.cours add column if not exists proposee_a uuid references prive.membres (id) on delete set null;
alter table public.cours add column if not exists proposition_refusee boolean not null default false;
create index if not exists cours_proposee_a on public.cours (proposee_a) where proposee_a is not null;

-- =================== 2. Seule Emma envoie, et seulement à une prof ===================
-- Sinon la base enlève la demande (une élève ou une prof ne peut pas remplir les cours d'une prof).
-- (les déclencheurs s'enchaînent par ordre alphabétique : « dates » remplit personne avant « proposition »)
create or replace function prive.verifier_proposition()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.proposee_a is not null and not (
       new.type = 'perso'
       and exists (select 1 from prive.membres where id = new.personne and role = 'admin')
       and exists (select 1 from prive.membres where id = new.proposee_a and role = 'prof')) then
    new.proposee_a := null;
  end if;
  return new;
end $$;
revoke execute on function prive.verifier_proposition() from public, anon, authenticated;
drop trigger if exists proposition on public.cours;
create trigger proposition before insert or update on public.cours for each row execute function prive.verifier_proposition();

-- =================== 3. Ce que la prof voit avant de répondre ===================
-- Les cours qu'Emma m'a envoyés
create or replace function prive.cours_proposes()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select id from public.cours where type = 'perso' and proposee_a = auth.uid() and prive.est_editrice();
$$;
revoke execute on function prive.cours_proposes() from public, anon;
grant execute on function prive.cours_proposes() to authenticated;

drop policy if exists "proposition" on public.cours;
create policy "proposition" on public.cours for select to authenticated using (
  (select prive.est_membre()) and id in (select prive.cours_proposes()));
-- Ses steps : seulement les steps communs (jamais un step privé d'Emma, même pas son nom)
drop policy if exists "proposition" on public.cours_steps;
create policy "proposition" on public.cours_steps for select to authenticated using (
  (select prive.est_membre()) and cours_id in (select prive.cours_proposes())
  and step_id in (select id from public.steps where proprietaire is null));

-- =================== 4. Répondre ===================
-- Valider : un nouveau cours donné de la prof (mêmes date, titre, programme, salle, choré), avec les steps communs
-- et les notes d'Emma ; Emma y est cochée présente ; l'ancien cours suivi est supprimé.
create or replace function public.valider_cours(id_cours bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  c public.cours;
  nouveau bigint;
begin
  select * into c from public.cours where id = id_cours for update;
  if c.id is null or c.type <> 'perso' or c.proposee_a is distinct from auth.uid() or not prive.est_editrice() then
    raise exception 'Ce cours ne t''est pas proposé.';
  end if;
  -- « personne » est remplie par la base avec la prof connectée (déclencheur « dates »)
  insert into public.cours (jour, type, titre, programme, salle, lien_chore)
    values (c.jour, 'donne', c.titre, c.programme, c.salle, c.lien_chore) returning id into nouveau;
  delete from public.cours_steps cs using public.steps s where cs.cours_id = c.id and cs.step_id = s.id and s.proprietaire is not null;
  update public.cours_steps set cours_id = nouveau where cours_id = c.id;
  update public.notes_cours set cours_id = nouveau where cours_id = c.id;
  insert into public.cours_eleves (cours_id, eleve) values (nouveau, c.personne) on conflict do nothing;
  delete from public.cours where id = c.id;
  return nouveau;
end $$;

-- « Pas mon cours » : il reste à Emma et n'est plus proposé (sauf si Emma change la prof)
create or replace function public.refuser_cours(id_cours bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.cours set proposee_a = null, proposition_refusee = true
  where id = id_cours and type = 'perso' and proposee_a = auth.uid() and prive.est_editrice();
  if not found then raise exception 'Ce cours ne t''est pas proposé.'; end if;
end $$;

revoke execute on function public.valider_cours(bigint), public.refuser_cours(bigint) from public, anon;
grant execute on function public.valider_cours(bigint), public.refuser_cours(bigint) to authenticated;

-- =================== 5. Droits colonne par colonne (en plus de ceux du script 13) ===================
grant insert (programme, proposee_a, proposition_refusee), update (programme, proposee_a, proposition_refusee) on public.cours to authenticated;

-- =================== 6. Vérification ===================
select 'ok : programme, demandes de validation (' || count(*) filter (where proposee_a is not null) || ' en attente)' as resultat
from public.cours;
