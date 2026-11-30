-- Unlock rune equipment and bonuses at 100 lifetime XP (level 2).
BEGIN;
CREATE OR REPLACE FUNCTION magical_seal.inventory_action(uid uuid, req uuid, kind text, args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
DECLARE pl magical_seal.players%ROWTYPE; old magical_seal.actions%ROWTYPE; item_name text; price int:=0; cnt bigint; receipt magical_seal.case_receipts%ROWTYPE; f magical_seal.figures%ROWTYPE; rune int; target_slot int; v_out jsonb:='{}'; base jsonb; booster_name text; rarity_tier int; available boolean; duration int;
BEGIN
 IF req IS NULL OR args IS NULL OR jsonb_typeof(args)<>'object' THEN RAISE EXCEPTION 'invalid request'; END IF;
 SELECT * INTO pl FROM magical_seal.players WHERE id=uid FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'unknown player'; END IF;
 SELECT * INTO old FROM magical_seal.actions WHERE player_id=uid AND request_id=req;
 IF FOUND THEN IF old.action IS DISTINCT FROM kind OR old.input IS DISTINCT FROM args THEN RAISE EXCEPTION 'request conflict'; END IF; RETURN old.result; END IF;
 IF kind IN ('buy_case','open_case') THEN
  item_name:=args->>'item';
  IF item_name IS NULL OR item_name NOT IN ('figure_case','rune_chest') THEN RAISE EXCEPTION 'unknown case'; END IF;
  IF item_name='figure_case' THEN
   available:=(SELECT count(*) FROM magical_seal.figures WHERE player_id=uid AND color<>'PRISMATIC') < CASE WHEN pl.octagram THEN 2160 ELSE 1920 END;
  ELSE available:=(SELECT count(*) FROM magical_seal.player_runes WHERE player_id=uid)<18; END IF;
  IF kind='buy_case' THEN
   IF NOT available THEN RAISE EXCEPTION 'collection complete'; END IF;
   price:=round(15*(100-(magical_seal.rune_bonuses(uid)->>'discount')::int)/100.0)::int;
   INSERT INTO magical_seal.inventory(player_id,item,quantity) VALUES(uid,item_name,1) ON CONFLICT(player_id,item) DO UPDATE SET quantity=inventory.quantity+1;
   INSERT INTO magical_seal.case_receipts(player_id,item,price) VALUES(uid,item_name,price);
   price:=-price;
  ELSE
   SELECT quantity INTO cnt FROM magical_seal.inventory WHERE player_id=uid AND item=item_name;
   IF coalesce(cnt,0)<1 THEN RAISE EXCEPTION 'no case'; END IF;
   -- Free cases are consumed first, then paid receipts in purchase order.
   IF cnt<=(SELECT count(*) FROM magical_seal.case_receipts WHERE player_id=uid AND item=item_name) THEN
    SELECT * INTO receipt FROM magical_seal.case_receipts WHERE player_id=uid AND item=item_name ORDER BY id LIMIT 1;
    DELETE FROM magical_seal.case_receipts WHERE id=receipt.id;
   END IF;
   UPDATE magical_seal.inventory SET quantity=quantity-1 WHERE player_id=uid AND item=item_name;
   IF NOT available THEN price:=coalesce(receipt.price,0);v_out:=jsonb_build_object('complete',true,'refund',price);
   ELSIF item_name='figure_case' THEN
    INSERT INTO magical_seal.figures(player_id,shape,color,size,speed,direction)
    SELECT uid,s,c,z,v,d FROM unnest(ARRAY['circle','triangle','compass','star','pentagon','ring','tri','diamond','octagram']) s
    CROSS JOIN unnest(ARRAY['#39FF14','#00FFCC','#00E5FF','#FFD300','#FF4500','#FF1744','#8A2BE2','#1E90FF']) c
    CROSS JOIN unnest(ARRAY[110,140,170,200,225]) z CROSS JOIN unnest(ARRAY[1,3,5]) v CROSS JOIN unnest(ARRAY[-1,1]) d
    WHERE (s<>'octagram' OR pl.octagram) AND NOT EXISTS(SELECT 1 FROM magical_seal.figures g WHERE g.player_id=uid AND (g.shape,g.color,g.size,g.speed,g.direction)=(s,c,z,v,d)) ORDER BY random() LIMIT 1 RETURNING * INTO f;
    IF NOT FOUND THEN RAISE EXCEPTION 'no available figure'; END IF;
    v_out:=jsonb_build_object('figure',to_jsonb(f)-'player_id');
   ELSE
    SELECT t INTO rarity_tier FROM generate_series(0,2) t WHERE EXISTS(SELECT 1 FROM generate_series(t*6+1,t*6+6) x WHERE NOT EXISTS(SELECT 1 FROM magical_seal.player_runes pr WHERE pr.player_id=uid AND pr.rune_id=x)) ORDER BY -ln(greatest(random(),0.000000000001))/(ARRAY[60,30,10])[t+1] LIMIT 1;
    SELECT x INTO rune FROM generate_series(rarity_tier*6+1,rarity_tier*6+6) x WHERE NOT EXISTS(SELECT 1 FROM magical_seal.player_runes pr WHERE pr.player_id=uid AND pr.rune_id=x) ORDER BY random() LIMIT 1;
    IF rune IS NULL THEN RAISE EXCEPTION 'no available rune'; END IF;
    INSERT INTO magical_seal.player_runes(player_id,rune_id) VALUES(uid,rune);v_out:=jsonb_build_object('rune_id',rune);
   END IF;
  END IF;
 ELSIF kind='equip_rune' THEN
  IF pl.total_xp<100 THEN RAISE EXCEPTION 'requires level 2' USING ERRCODE='22023'; END IF;
  rune:=(args->>'rune')::int;target_slot:=(args->>'slot')::int;
  IF rune IS NULL OR NOT EXISTS(SELECT 1 FROM magical_seal.player_runes WHERE player_id=uid AND rune_id=rune) OR (target_slot IS NOT NULL AND target_slot NOT BETWEEN 1 AND 3) THEN RAISE EXCEPTION 'invalid rune or slot'; END IF;
  UPDATE magical_seal.player_runes SET slot=NULL WHERE player_id=uid AND (rune_id=rune OR slot=target_slot);
  UPDATE magical_seal.player_runes SET slot=target_slot WHERE player_id=uid AND rune_id=rune;
 ELSIF kind='buy_booster' THEN
  booster_name:=args->>'booster';
  IF booster_name IS NULL OR booster_name NOT IN ('double_seal','xp_rush') THEN RAISE EXCEPTION 'unknown booster'; END IF;
  IF EXISTS(SELECT 1 FROM magical_seal.player_boosters WHERE player_id=uid AND booster=booster_name AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'booster active'; END IF;
  price:=-round((CASE booster_name WHEN 'double_seal' THEN 15 ELSE 10 END)*(100-(magical_seal.rune_bonuses(uid)->>'discount')::int)/100.0)::int;
  duration:=CASE booster_name WHEN 'double_seal' THEN 600 ELSE 300 END;
  INSERT INTO magical_seal.player_boosters VALUES(uid,booster_name,clock_timestamp()+make_interval(secs=>duration)) ON CONFLICT(player_id,booster) DO UPDATE SET expires_at=excluded.expires_at;
 ELSE RAISE EXCEPTION 'unsupported inventory action'; END IF;
 IF price<>0 THEN base:=magical_seal.apply_currency_action(uid,req,kind,price,0);
 ELSE UPDATE magical_seal.players SET revision=revision+1 WHERE id=uid RETURNING * INTO pl;
 base:=jsonb_build_object('request_id',req,'spheres',pl.spheres::text,'seal_units',pl.seal_units::text,'revision',pl.revision::text);
 INSERT INTO magical_seal.actions(player_id,request_id,action,input,result) VALUES(uid,req,kind,args,base); END IF;
 v_out:=base||v_out;UPDATE magical_seal.actions SET input=args,result=v_out WHERE player_id=uid AND request_id=req;
 RETURN v_out;
END $function$;
CREATE OR REPLACE FUNCTION magical_seal.rune_bonuses(p_player uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'magical_seal'
AS $function$
 WITH r AS (SELECT coalesce(array_agg(rune_id),ARRAY[]::integer[]) ids FROM magical_seal.player_runes WHERE player_id=p_player AND slot IS NOT NULL AND EXISTS(SELECT 1 FROM magical_seal.players WHERE id=p_player AND total_xp>=100)),
 b AS (SELECT ids, ARRAY(SELECT (SELECT coalesce(sum(CASE WHEN e IN (3) THEN (ARRAY[5,10,15])[((i-1)/6)+1] WHEN e=5 THEN ((i-1)/6)+1 ELSE 2*(((i-1)/6)+1) END),0)::integer FROM unnest(ids) i WHERE (i-1)%6+1=e) FROM generate_series(1,6) e ORDER BY e) v FROM r)
 SELECT jsonb_build_object('seal',least(12,v[1]+CASE WHEN ids @> ARRAY[1,7] THEN 1 ELSE 0 END),'xp',least(12,v[2]),'refund',least(30,v[3]),'mining',least(12,v[4]+CASE WHEN ids @> ARRAY[4,10] THEN 1 ELSE 0 END),'extra',least(6,v[5]),'discount',least(12,v[6]+CASE WHEN ids @> ARRAY[6,18] THEN 1 ELSE 0 END)) FROM b
$function$;
COMMIT;
