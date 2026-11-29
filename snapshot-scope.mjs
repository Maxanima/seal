// The scope is an optimization, not an authorization mechanism.
export const snapshotScope=body=>body?.snapshot_protocol===1&&body?.snapshot_scope==='main'?'main':'full';
export const validPlayerId=uid=>typeof uid==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(uid);
