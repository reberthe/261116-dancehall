-- 17_vider_note_attribution.sql — version 5e
-- Vide « Note sur l'attribution » de tous les steps (retirée de l'appli). Les sources restent.
-- La colonne reste (vide) : aucun autre script à changer.
-- ⚠️ Fais d'abord la sauvegarde (09_sauvegarde.sql) : ce qui est effacé ne revient qu'avec une restauration.
-- Rejouable : la 2e fois, rien ne change. À relancer après une restauration d'une ancienne sauvegarde.

update public.steps set note_attribution = null where note_attribution is not null;

-- Vérification : encore_remplies doit valoir 0
select count(*) filter (where note_attribution is not null) as encore_remplies, count(*) as steps from public.steps;
