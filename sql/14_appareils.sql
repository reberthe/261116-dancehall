-- 14_appareils.sql
-- Limite d'appareils : 2 par élève, 3 par prof, pas de limite pour Emma.
-- Un « appareil » = une connexion (session Supabase) sur un téléphone ou un ordi. L'appli l'enregistre juste après la connexion.
-- Un appareil en trop ne voit rien : l'appli affiche « Trop d'appareils, demande à Emma ».
-- Se déconnecter libère la place. Une connexion qui n'existe plus chez Supabase est oubliée toute seule.
-- À lancer dans Supabase → SQL Editor, APRÈS 13_profs_eleves.sql. Rejouable sans erreur.

create table if not exists prive.appareils (
  session_id uuid primary key,
  personne uuid not null references prive.membres (id) on delete cascade,
  appareil text check (length(appareil) <= 40),
  ajoute_le timestamptz not null default now()
);
create index if not exists appareils_personne on prive.appareils (personne);
revoke all on prive.appareils from public, anon, authenticated;

-- Combien d'appareils par rôle (null = pas de limite)
create or replace function prive.limite_appareils(r text)
returns int language sql immutable set search_path = '' as $$
  select case r when 'admin' then null when 'prof' then 3 when 'eleve' then 2 end;
$$;

-- Le rôle ne compte que sur un appareil enregistré (sauf pour Emma).
-- Toutes les règles passent par cette fonction (est_membre, est_editrice, est_admin) : un appareil en trop ne voit rien.
create or replace function prive.role_actuel()
returns text language sql stable security definer set search_path = '' as $$
  select m.role from prive.membres m
  where m.id = auth.uid()
    and (m.role = 'admin' or exists (
      select 1 from prive.appareils a
      where a.personne = m.id and a.session_id = nullif(auth.jwt() ->> 'session_id', '')::uuid));
$$;

-- Pour l'appli, juste après la connexion : enregistre cet appareil s'il reste de la place.
-- Réponses : 'ok', 'plein', 'pas_membre', 'sans_session'
create or replace function public.enregistrer_appareil(nom_appareil text)
returns text language plpgsql security definer set search_path = '' as $$
declare
  moi uuid := auth.uid();
  sid uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  mon_role text;
  limite int;
  nb int;
begin
  select role into mon_role from prive.membres where id = moi;
  if mon_role is null then return 'pas_membre'; end if;
  if sid is null then return 'sans_session'; end if;
  if exists (select 1 from prive.appareils where session_id = sid and personne = moi) then return 'ok'; end if;

  -- On oublie les connexions qui n'existent plus (déconnexion, session supprimée par Emma)
  begin
    delete from prive.appareils a where a.personne = moi
      and not exists (select 1 from auth.sessions s where s.id = a.session_id);
  exception when others then null;   -- si la table des sessions n'est pas lisible, on garde tout
  end;

  limite := prive.limite_appareils(mon_role);
  select count(*) into nb from prive.appareils where personne = moi;
  if limite is not null and nb >= limite then return 'plein'; end if;

  insert into prive.appareils (session_id, personne, appareil)
  values (sid, moi, left(coalesce(nullif(trim(nom_appareil), ''), 'Appareil'), 40))
  on conflict (session_id) do nothing;
  return 'ok';
end $$;

-- Pour l'appli, juste avant de se déconnecter : libère la place de cet appareil
create or replace function public.liberer_appareil()
returns void language sql security definer set search_path = '' as $$
  delete from prive.appareils
  where personne = auth.uid() and session_id = nullif(auth.jwt() ->> 'session_id', '')::uuid;
$$;

revoke execute on function public.enregistrer_appareil(text), public.liberer_appareil() from public, anon;
grant execute on function public.enregistrer_appareil(text), public.liberer_appareil() to authenticated;
revoke execute on function prive.limite_appareils(text) from public, anon;
grant execute on function prive.limite_appareils(text) to authenticated;

-- Vérification : les appareils déjà enregistrés (vide la première fois)
select 'limites : élève ' || prive.limite_appareils('eleve') || ', prof ' || prive.limite_appareils('prof') || ', Emma sans limite' as resultat
union all
select m.prenom || ' : ' || count(a.*) || ' appareil(s)' from prive.membres m left join prive.appareils a on a.personne = m.id
group by m.prenom;
