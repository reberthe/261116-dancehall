-- 18_programme_validation.sql — versions 5g et 5h
-- 1. Le programme d'un cours (DCS, E&P, cours privé…), tapé à la main.
-- 2. Emma peut envoyer un de ses cours suivis à la prof qui l'a donné : la prof le valide (il devient son cours donné,
--    Emma y est cochée présente) ou répond « Pas mon cours » (il reste à Emma).
--    Seule Emma peut envoyer un cours ; seule la prof concernée peut répondre.
-- 3. (5h) Emma ou une prof invite d'autres membres à un de ses cours suivis : l'invitée le voit dans ses cours suivis,
--    avec ses notes à elle, mais seulement les steps qu'elle voit déjà (une invitation n'ouvre aucun step).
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

-- =================== 3 bis. Invitations à un cours suivi (5h) ===================
create table if not exists public.cours_invites (
  cours_id bigint not null references public.cours (id) on delete cascade,
  personne uuid not null references prive.membres (id) on delete cascade,
  prenom_invitant text,                         -- rempli par la base (pour que l'invitée sache qui l'a invitée)
  invite_le timestamptz not null default now(),
  primary key (cours_id, personne)
);
alter table public.cours_invites enable row level security;
create index if not exists cours_invites_personne on public.cours_invites (personne);

create or replace function prive.invitant()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  select m.prenom into new.prenom_invitant from public.cours c join prive.membres m on m.id = c.personne where c.id = new.cours_id;
  return new;
end $$;
revoke execute on function prive.invitant() from public, anon, authenticated;
drop trigger if exists invitant on public.cours_invites;
create trigger invitant before insert or update on public.cours_invites for each row execute function prive.invitant();

-- Mes cours suivis où je peux inviter (Emma et les profs, seulement les leurs)
create or replace function prive.cours_ou_j_invite()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select id from public.cours where personne = auth.uid() and type = 'perso' and prive.est_editrice();
$$;
-- Les cours suivis où je suis invitée
create or replace function prive.cours_ou_je_suis_invitee()
returns setof bigint language sql stable security definer set search_path = '' as $$
  select ci.cours_id from public.cours_invites ci join public.cours c on c.id = ci.cours_id
  where ci.personne = auth.uid() and c.type = 'perso' and prive.est_membre();
$$;
revoke execute on function prive.cours_ou_j_invite(), prive.cours_ou_je_suis_invitee() from public, anon;
grant execute on function prive.cours_ou_j_invite(), prive.cours_ou_je_suis_invitee() to authenticated;

-- Qui voit / ajoute / retire une invitation
drop policy if exists "lecture" on public.cours_invites;
create policy "lecture" on public.cours_invites for select to authenticated using (
  ((select prive.est_membre()) and personne = (select auth.uid())) or cours_id in (select prive.cours_ou_j_invite()));
drop policy if exists "inviter" on public.cours_invites;
create policy "inviter" on public.cours_invites for insert to authenticated with check (
  cours_id in (select prive.cours_ou_j_invite()) and personne <> (select auth.uid()));
drop policy if exists "retirer" on public.cours_invites;
create policy "retirer" on public.cours_invites for delete to authenticated using (
  cours_id in (select prive.cours_ou_j_invite()) or ((select prive.est_membre()) and personne = (select auth.uid())));
revoke all on public.cours_invites from anon, authenticated;
grant select, delete on public.cours_invites to authenticated;
grant insert (cours_id, personne) on public.cours_invites to authenticated;

-- L'invitée voit le cours, ses steps (seulement ceux qu'elle voit déjà), et y écrit ses notes à elle
drop policy if exists "invitee" on public.cours;
create policy "invitee" on public.cours for select to authenticated using (id in (select prive.cours_ou_je_suis_invitee()));
drop policy if exists "invitee" on public.cours_steps;
create policy "invitee" on public.cours_steps for select to authenticated using (
  cours_id in (select prive.cours_ou_je_suis_invitee()) and step_id in (select prive.steps_visibles()));
drop policy if exists "invitee" on public.notes_cours;
create policy "invitee" on public.notes_cours for all to authenticated
  using ((select prive.est_membre()) and personne = (select auth.uid()) and cours_id in (select prive.cours_ou_je_suis_invitee()))
  with check ((select prive.est_membre()) and personne = (select auth.uid()) and cours_id in (select prive.cours_ou_je_suis_invitee()));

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
  -- (5h) les invitées d'Emma deviennent présentes (la prof les voit et peut en décocher)
  insert into public.cours_eleves (cours_id, eleve)
    select nouveau, ci.personne from public.cours_invites ci where ci.cours_id = c.id and ci.personne <> auth.uid() on conflict do nothing;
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
select 'ok : programme, demandes de validation (' || count(*) filter (where proposee_a is not null) || ' en attente), invitations ('
  || (select count(*) from public.cours_invites) || ')' as resultat
from public.cours;
