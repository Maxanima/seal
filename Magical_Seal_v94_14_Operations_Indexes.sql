BEGIN;
-- Time-oriented reporting indexes; all existing permissions and data unchanged.
CREATE INDEX IF NOT EXISTS operations_actions_created ON magical_seal.actions(created_at);
CREATE INDEX IF NOT EXISTS operations_ledger_created ON magical_seal.ledger(created_at);
CREATE INDEX IF NOT EXISTS operations_players_created ON magical_seal.players(created_at);
COMMIT;
