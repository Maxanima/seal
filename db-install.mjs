import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
export const smokeFiles=['beta-smoke.sql','social-traversal-smoke.sql','audit-smoke.sql','aporia-history-smoke.sql','main-snapshot-smoke.sql'];
export function unwrap(sql,ending){
 const lines=sql.split(/\r?\n/); const executable=lines.map((s,i)=>[s.trim(),i]).filter(([s])=>s&&!s.startsWith('--'));
 if(executable[0]?.[0].toUpperCase()!=='BEGIN;'||executable.at(-1)?.[0].toUpperCase()!==ending+';')throw Error('Unexpected outer transaction markers');
 const start=executable[0][1],end=executable.at(-1)[1];
 if(lines.slice(start+1,end).some(s=>/^\s*(BEGIN|COMMIT|ROLLBACK)\s*;\s*$/i.test(s)))throw Error('Unexpected nested transaction marker');
 return lines.slice(start+1,end).join('\n');
}
export function loadPlan(){
 const read=f=>readFileSync(new URL(f,import.meta.url),'utf8');
 const names=read('migration-order.txt').trim().split(/\r?\n/);
 if(new Set(names).size!==names.length||names.some(n=>!/^Magical_Seal_v[\w]+\.sql$/.test(n)))throw Error('Invalid migration list');
 return {migrations:names.map(name=>({name,sql:unwrap(read(name),'COMMIT')})),smokes:smokeFiles.map(name=>({name,sql:unwrap(read(name),'ROLLBACK')}))};
}
export async function install(client,plan=loadPlan(),log=console.log){
 await client.query('BEGIN');
 try{
  await client.query("SET LOCAL lock_timeout='15s'; SET LOCAL statement_timeout='120s'");
  await client.query('SELECT pg_advisory_xact_lock(940001::bigint)');
  const {rows}=await client.query("SELECT to_regnamespace('magical_seal') IS NOT NULL AS present");
  if(rows[0]?.present!==false)throw Error('Schema exists or preflight failed; use a dedicated fresh staging database');
  for(const {name,sql} of plan.migrations){log('Applying '+name);await client.query(sql);}
  for(const {name,sql} of plan.smokes){log('Checking '+name);await client.query('SAVEPOINT smoke');await client.query(sql);await client.query('ROLLBACK TO SAVEPOINT smoke');await client.query('RELEASE SAVEPOINT smoke');}
  await client.query('COMMIT'); log('Committed migrations and passed rollback smoke scenarios');
 }catch(e){try{await client.query('ROLLBACK')}catch{}throw e;}
}
if(process.argv[1]===fileURLToPath(import.meta.url)){
 if(process.env.CONFIRM_FRESH_STAGING!=='YES'||!process.env.MIGRATION_DATABASE_URL)throw Error('Dedicated fresh staging only: set CONFIRM_FRESH_STAGING=YES and MIGRATION_DATABASE_URL');
 const {default:pg}=await import('pg');const c=new pg.Client({connectionString:process.env.MIGRATION_DATABASE_URL,connectionTimeoutMillis:10000});
 await c.connect();try{await install(c)}catch(e){console.error('Installation failed and rollback attempted:',e.code||'',e.message);process.exitCode=1;}finally{await c.end();}
}
