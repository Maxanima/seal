BEGIN;
CREATE TABLE magical_seal.announcements (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 title text NOT NULL CHECK(char_length(btrim(title)) BETWEEN 1 AND 100),
 body text NOT NULL CHECK(char_length(btrim(body)) BETWEEN 1 AND 2000),
 category text NOT NULL CHECK(category IN ('news','update','event','maintenance')),
 pinned boolean NOT NULL DEFAULT false,
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','published','archived')),
 created_at timestamptz NOT NULL DEFAULT now(),
 published_at timestamptz,
 CHECK(status<>'published' OR published_at IS NOT NULL)
);
CREATE INDEX announcements_feed ON magical_seal.announcements(pinned DESC,published_at DESC,id) WHERE status='published';
CREATE INDEX announcements_admin ON magical_seal.announcements(created_at DESC,id);
CREATE TABLE magical_seal.announcement_events (
 request_id uuid PRIMARY KEY, actor_id uuid NOT NULL REFERENCES magical_seal.players(id),
 announcement_id uuid NOT NULL REFERENCES magical_seal.announcements(id),
 command text NOT NULL CHECK(command IN ('create','publish','archive')),
 payload jsonb NOT NULL, result jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX announcement_events_history ON magical_seal.announcement_events(announcement_id,created_at DESC,request_id);
ALTER TABLE magical_seal.announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.announcement_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.announcements,magical_seal.announcement_events FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON magical_seal.announcements TO service_role;
GRANT SELECT,INSERT ON magical_seal.announcement_events TO service_role;
CREATE FUNCTION magical_seal.announcement_command(p_actor uuid,p_request uuid,p_payload jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE prior magical_seal.announcement_events%ROWTYPE; item magical_seal.announcements%ROWTYPE; cmd text:=p_payload->>'command'; res jsonb;
BEGIN
 IF p_actor IS NULL OR p_request IS NULL OR cmd IS NULL OR cmd NOT IN ('create','publish','archive') THEN RAISE EXCEPTION 'invalid announcement'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('announcement:'||p_request::text,0));
 SELECT * INTO prior FROM magical_seal.announcement_events WHERE request_id=p_request;
 IF FOUND THEN
  IF prior.actor_id<>p_actor OR prior.payload IS DISTINCT FROM p_payload THEN RAISE EXCEPTION 'request conflict'; END IF;
  RETURN prior.result;
 END IF;
 IF cmd='create' THEN
  INSERT INTO magical_seal.announcements(title,body,category,pinned) VALUES(p_payload->>'title',p_payload->>'body',p_payload->>'category',(p_payload->>'pinned')::boolean) RETURNING * INTO item;
 ELSIF cmd='publish' THEN
  UPDATE magical_seal.announcements SET status='published',published_at=clock_timestamp() WHERE id=(p_payload->>'id')::uuid AND status='draft' RETURNING * INTO item;
 ELSE
  UPDATE magical_seal.announcements SET status='archived' WHERE id=(p_payload->>'id')::uuid AND status IN ('draft','published') RETURNING * INTO item;
 END IF;
 IF item.id IS NULL THEN RAISE EXCEPTION 'announcement unavailable'; END IF;
 res:=jsonb_build_object('item',to_jsonb(item));
 INSERT INTO magical_seal.announcement_events(request_id,actor_id,announcement_id,command,payload,result) VALUES(p_request,p_actor,item.id,cmd,p_payload,res);
 RETURN res;
END $$;
REVOKE ALL ON FUNCTION magical_seal.announcement_command(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.announcement_command(uuid,uuid,jsonb) TO service_role;
COMMIT;
