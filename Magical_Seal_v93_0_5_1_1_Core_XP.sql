BEGIN;
CREATE OR REPLACE FUNCTION magical_seal.core_generation_mastery() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE c magical_seal.cores%ROWTYPE;
BEGIN
 IF NEW.action='seal_generation_staging' AND NEW.result ? 'figure_mastery' AND NOT (OLD.result ? 'figure_mastery') THEN
 UPDATE magical_seal.cores SET mastery_xp=least(50000,mastery_xp+2) WHERE player_id=NEW.player_id AND equipped RETURNING * INTO c;
 IF FOUND THEN NEW.result:=NEW.result||jsonb_build_object('core_mastery',to_jsonb(c)); END IF;
 END IF; RETURN NEW;
END $$;
COMMIT;
