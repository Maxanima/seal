import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('./index.html',import.meta.url),'utf8');
const one=n=>{const m=html.match(new RegExp('function '+n+'\\([^\\n]*\\)\\{[^\\n]*\\}'));assert.ok(m,n);return m[0];};
test('UTC ritual periods, claim totals, level and stale-period gates',()=>{
 const helpers=['ritualUtcPeriod','ritualPeriodCurrent','ritualResetLabel','ritualSummary'].map(one).join('\n');
 new Function('assert',helpers+`
 const MS_SERVER=true,DISCOVERY_LEVELS={rituals:4};let level=4,ritualPeriods={day:null,week:null},questClaimed={},values={};
 const questValue=q=>values[q.id]||0;
 const t=Date.parse('2026-11-29T23:59:59Z');
 assert.equal(ritualUtcPeriod('weekly',t),'2026-11-23');
 assert.equal(ritualUtcPeriod('weekly',t+1000),'2026-11-30');
 assert.equal(ritualResetLabel('daily',t),'00:00:01');
 ritualPeriods.day=ritualUtcPeriod('daily');const defs=[{id:'dq1',goal:15,reward:{spheres:6,xp:20}},{id:'dq2',goal:2,reward:{spheres:10,xp:35}},{id:'dq3',goal:30,reward:{spheres:8,xp:25}}];
 values={dq1:15,dq2:2,dq3:4};questClaimed.d_dq1=true;
 const x=ritualSummary('daily',defs);assert.equal(x.ready,1);assert.equal(x.claimed,1);assert.equal(x.complete,2);assert.equal(x.spheres,10);assert.equal(x.xp,35);
 level=3;assert.equal(ritualSummary('daily',defs).ready,0);level=4;
 ritualPeriods.day='2000-01-01';assert.equal(ritualSummary('daily',defs).ready,0);`)(assert);
});
