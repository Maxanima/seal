BEGIN;
CREATE TABLE magical_seal.support_tickets(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 player_id uuid NOT NULL REFERENCES magical_seal.players(id),
 category text NOT NULL CHECK(category IN ('mining','account','currency','collection','marketplace','aporia','referrals','bug','suggestions','other')),
 subject text NOT NULL CHECK(char_length(btrim(subject)) BETWEEN 1 AND 100),
 status text NOT NULL DEFAULT 'new' CHECK(status IN ('new','in_progress','awaiting_player','resolved')),
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 reply_version integer NOT NULL DEFAULT 0, seen_version integer NOT NULL DEFAULT 0,
 CHECK(seen_version BETWEEN 0 AND reply_version)
);
CREATE INDEX support_player_tickets ON magical_seal.support_tickets(player_id,created_at DESC,id);
CREATE INDEX support_queue ON magical_seal.support_tickets(status,updated_at DESC,id);
CREATE TABLE magical_seal.support_messages(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), ticket_id uuid NOT NULL REFERENCES magical_seal.support_tickets(id),
 actor_id uuid NOT NULL REFERENCES magical_seal.players(id),
 kind text NOT NULL CHECK(kind IN ('player','support','note','status')),
 body text NOT NULL CHECK(char_length(btrim(body)) BETWEEN 1 AND 2000),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX support_thread ON magical_seal.support_messages(ticket_id,created_at DESC,id);
CREATE INDEX support_message_rate ON magical_seal.support_messages(actor_id,created_at DESC) WHERE kind='player';
CREATE TABLE magical_seal.support_requests(
 request_id uuid PRIMARY KEY, actor_id uuid NOT NULL REFERENCES magical_seal.players(id), payload jsonb NOT NULL,
 admin boolean NOT NULL, result jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE magical_seal.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.support_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE magical_seal.support_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON magical_seal.support_tickets,magical_seal.support_messages,magical_seal.support_requests FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE ON magical_seal.support_tickets TO service_role;
GRANT SELECT,INSERT ON magical_seal.support_messages,magical_seal.support_requests TO service_role;
CREATE FUNCTION magical_seal.support_command(p_actor uuid,p_request uuid,p_admin boolean,p_payload jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,magical_seal AS $$
DECLARE prior magical_seal.support_requests%ROWTYPE; t magical_seal.support_tickets%ROWTYPE; cmd text:=p_payload->>'command'; msg text; k text; result jsonb;
BEGIN
 IF p_actor IS NULL OR p_request IS NULL OR p_admin IS NULL OR cmd IS NULL OR (p_admin AND cmd NOT IN ('reply','note','status')) OR (NOT p_admin AND cmd NOT IN ('create','reply')) THEN RAISE EXCEPTION 'invalid support request'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('support-request:'||p_request::text,0));
 SELECT * INTO prior FROM magical_seal.support_requests WHERE request_id=p_request;
 IF FOUND THEN
  IF prior.actor_id<>p_actor OR prior.admin<>p_admin OR prior.payload IS DISTINCT FROM p_payload THEN RAISE EXCEPTION 'request conflict'; END IF;
  RETURN prior.result;
 END IF;
 IF NOT p_admin THEN
  PERFORM pg_advisory_xact_lock(hashtextextended('support-player:'||p_actor::text,0));
  IF (SELECT count(*) FROM magical_seal.support_messages WHERE actor_id=p_actor AND kind='player' AND created_at>=now()-interval '24 hours')>=30 THEN RAISE EXCEPTION 'support message limit'; END IF;
 END IF;
 IF cmd='create' THEN
  IF (SELECT count(*) FROM magical_seal.support_tickets WHERE player_id=p_actor AND status<>'resolved')>=3 OR (SELECT count(*) FROM magical_seal.support_tickets WHERE player_id=p_actor AND created_at>=now()-interval '24 hours')>=5 THEN RAISE EXCEPTION 'support ticket limit'; END IF;
  INSERT INTO magical_seal.support_tickets(player_id,category,subject) VALUES(p_actor,p_payload->>'category',p_payload->>'subject') RETURNING * INTO t;
  k:='player';msg:=p_payload->>'body';
 ELSE
  SELECT * INTO t FROM magical_seal.support_tickets WHERE id=(p_payload->>'id')::uuid AND (p_admin OR player_id=p_actor) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ticket unavailable'; END IF;
  IF cmd<>'note' AND t.status='resolved' THEN RAISE EXCEPTION 'ticket resolved'; END IF;
  IF cmd='status' THEN
   IF p_payload->>'status' IS NULL OR p_payload->>'status' NOT IN ('new','in_progress','awaiting_player','resolved') OR t.status=p_payload->>'status' THEN RAISE EXCEPTION 'invalid status'; END IF;
   k:='status';msg:=p_payload->>'status';
   UPDATE magical_seal.support_tickets SET status=msg,updated_at=clock_timestamp(),reply_version=reply_version+1 WHERE id=t.id RETURNING * INTO t;
  ELSIF cmd='note' THEN k:='note';msg:=p_payload->>'body';
  ELSE
   k:=CASE WHEN p_admin THEN 'support' ELSE 'player' END;msg:=p_payload->>'body';
   UPDATE magical_seal.support_tickets SET status=CASE WHEN p_admin THEN 'awaiting_player' ELSE 'new' END,updated_at=clock_timestamp(),reply_version=reply_version+CASE WHEN p_admin THEN 1 ELSE 0 END WHERE id=t.id RETURNING * INTO t;
  END IF;
 END IF;
 INSERT INTO magical_seal.support_messages(ticket_id,actor_id,kind,body) VALUES(t.id,p_actor,k,msg);
 result:=jsonb_build_object('id',t.id,'status',t.status);
 INSERT INTO magical_seal.support_requests(request_id,actor_id,payload,admin,result) VALUES(p_request,p_actor,p_payload,p_admin,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION magical_seal.support_command(uuid,uuid,boolean,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION magical_seal.support_command(uuid,uuid,boolean,jsonb) TO service_role;
COMMIT;
