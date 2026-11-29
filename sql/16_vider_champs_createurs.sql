-- 16_vider_champs_createurs.sql — version 5d
-- Vide « autres noms », « année de début », « histoire » et « liens » de tous les créateurs.
-- Ces champs ne sont plus dans l'appli. Les colonnes restent (vides) : aucun autre script à changer.
-- ⚠️ Fais d'abord la sauvegarde (09_sauvegarde.sql) : ce qui est effacé ne revient qu'avec une restauration.
-- Rejouable : la 2e fois, rien ne change. À relancer après une restauration d'une ancienne sauvegarde.

update public.createurs
set autres_noms = null, annee_debut = null, histoire = null, liens = '{}'
where autres_noms is not null or annee_debut is not null or histoire is not null or cardinality(liens) > 0;

-- Vérification : encore_remplis doit valoir 0
select count(*) filter (where autres_noms is not null or annee_debut is not null or histoire is not null or cardinality(liens) > 0) as encore_remplis,
       count(*) as createurs
from public.createurs;
