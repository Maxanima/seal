BEGIN;
ALTER TABLE magical_seal.aporia_reserve ALTER COLUMN next_at SET DEFAULT (now()+interval '3 hours');
-- Convert existing 24-hour deadlines to the same cycle start plus three hours.
UPDATE magical_seal.aporia_reserve SET next_at=next_at-interval '21 hours';
CREATE OR REPLACE FUNCTION magical_seal.aporia_refresh(p uuid) RETURNS magical_seal.aporia_reserve LANGUAGE plpgsql SET search_path=pg_catalog,magical_seal AS $$
DECLARE r magical_seal.aporia_reserve%ROWTYPE; cap integer; t timestamptz:=clock_timestamp();
BEGIN
 PERFORM magical_seal.aporia_init(p);
 SELECT magical_seal.aporia_capacity(count(*)) INTO cap FROM (SELECT 1 FROM magical_seal.aporia_visited WHERE player_id=p AND world_version=1 LIMIT 2000) q;
 SELECT * INTO r FROM magical_seal.aporia_reserve WHERE player_id=p FOR UPDATE;
 IF r.next_at<=t THEN r.daily:=cap; r.next_at:=t+interval '3 hours'; END IF;
 UPDATE magical_seal.aporia_reserve SET daily=r.daily,next_at=r.next_at WHERE player_id=p RETURNING * INTO r;
 RETURN r;
END $$;
COMMIT;
