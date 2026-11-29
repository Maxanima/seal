-- Magical Seal v93.0.1: isolated staging schema for Supabase.
-- Run only in a test project. No changes to legacy public."Players".
BEGIN;
CREATE SCHEMA magical_seal;
REVOKE ALL ON SCHEMA magical_seal FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA magical_seal TO authenticated, service_role;
CREATE TABLE magical_seal.players (
 id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 telegram_id bigint UNIQUE CHECK (telegram_id > 0),
 total_xp numeric(24,6) NOT NULL DEFAULT 0 CHECK(total_xp >= 0),
 spheres bigint NOT NULL DEFAULT 100 CHECK(spheres >= 0),
 seal_units bigint NOT NULL DEFAULT 0 CHECK(seal_units >= 0), -- 1 SEAL = 10^10 units
 octagram boolean NOT NULL DEFAULT false,
 revision bigint NOT NULL DEFAULT 0 CHECK(revision >= 0),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE magical_seal.figures (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 shape text NOT NULL CHECK(shape IN ('circle','triangle','compass','star','pentagon','ring','tri','diamond','octagram')),
 color text NOT NULL CHECK(color IN ('#39FF14','#00FFCC','#00E5FF','#FFD300','#FF4500','#FF1744','#8A2BE2','#1E90FF','PRISMATIC')),
 size integer NOT NULL CHECK(size IN (110,140,170,200,225)),
 speed integer NOT NULL CHECK(speed IN (1,3,5)), -- thousandths
 direction integer NOT NULL CHECK(direction IN (-1,1)),
 mastery_xp numeric(20,6) NOT NULL DEFAULT 0 CHECK(mastery_xp BETWEEN 0 AND 2750),
 ascended boolean NOT NULL DEFAULT false,
 resonance_claimed boolean NOT NULL DEFAULT false,
 awakening_claimed boolean NOT NULL DEFAULT false,
 UNIQUE(player_id,shape,color,size,speed,direction),
 UNIQUE(player_id,id)
);
CREATE TABLE magical_seal.cores (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 name text NOT NULL CHECK(name IN ('Genesis','Quantum','Solar','Singularity','Eternity')),
 stage integer NOT NULL CHECK(stage BETWEEN 1 AND 3),
 mastery_xp integer NOT NULL DEFAULT 0 CHECK(mastery_xp BETWEEN 0 AND 50000),
 color_level integer NOT NULL DEFAULT 1 CHECK(color_level BETWEEN 1 AND 10),
 equipped boolean NOT NULL DEFAULT false,
 CHECK(mastery_xp >= (ARRAY[0,100,300,750,1500,3000,6000,12000,25000,50000])[color_level]),
 PRIMARY KEY(player_id,name)
);
CREATE UNIQUE INDEX one_equipped_core ON magical_seal.cores(player_id) WHERE equipped;
CREATE TABLE magical_seal.inventory (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 item text NOT NULL, quantity bigint NOT NULL CHECK(quantity >= 0), PRIMARY KEY(player_id,item)
);
CREATE TABLE magical_seal.aporia_state (
 player_id uuid PRIMARY KEY REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 world_version integer NOT NULL DEFAULT 1 CHECK(world_version > 0),
 cell integer NOT NULL DEFAULT 999999 CHECK(cell BETWEEN 0 AND 999999),
 state jsonb NOT NULL DEFAULT '{}' CHECK(jsonb_typeof(state)='object')
);
CREATE TABLE magical_seal.aporia_claims (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 world_version integer NOT NULL CHECK(world_version > 0),
 cell integer NOT NULL CHECK(cell BETWEEN 0 AND 999999),
 reward jsonb NOT NULL CHECK(jsonb_typeof(reward)='object'),
 PRIMARY KEY(player_id,world_version,cell)
);
CREATE TABLE magical_seal.cooldowns (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 action text NOT NULL, available_at timestamptz NOT NULL, PRIMARY KEY(player_id,action)
);
CREATE TABLE magical_seal.actions (
 player_id uuid NOT NULL REFERENCES magical_seal.players(id) ON DELETE CASCADE,
 request_id uuid NOT NULL, action text NOT NULL, result jsonb NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(player_id,request_id)
);
CREATE TABLE magical_seal.ledger (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 player_id uuid NOT NULL, request_id uuid NOT NULL,
 currency text NOT NULL CHECK(currency IN ('SPHERES','SEAL_UNITS')),
 delta bigint NOT NULL CHECK(delta <> 0), balance_after bigint NOT NULL CHECK(balance_after >= 0),
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(player_id,request_id) REFERENCES magical_seal.actions(player_id,request_id) ON DELETE CASCADE,
 UNIQUE(player_id,request_id,currency)
);
-- Client read-only access to its own rows; no write policies or grants.
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['players','figures','cores','inventory','aporia_state','aporia_claims','cooldowns','actions','ledger'] LOOP
  EXECUTE format('ALTER TABLE magical_seal.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON magical_seal.%I FROM PUBLIC, anon, authenticated',t);
  EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON magical_seal.%I TO service_role',t);
  IF t IN ('players','figures','cores','inventory','cooldowns') THEN
   EXECUTE format('GRANT SELECT ON magical_seal.%I TO authenticated',t);
   EXECUTE format('CREATE POLICY own_read ON magical_seal.%I FOR SELECT TO authenticated USING ((SELECT auth.uid()) = %I)',t,CASE WHEN t='players' THEN 'id' ELSE 'player_id' END);
  END IF;
 END LOOP;
END $$;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA magical_seal TO service_role;
COMMIT;
