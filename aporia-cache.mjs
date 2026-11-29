// In-memory cache of visited cells only. Transport must authenticate server-side.
export class ChunkCache {
  #fetch; #limit; #ttl; #clock; #scope=null; #epoch=0; #snapshot=0; #entries=new Map(); #pending=new Map();
  constructor(fetchNeighborhood,{limit=64,ttl=30000,clock=Date.now}={}) {
    if(typeof fetchNeighborhood!=='function'||!Number.isInteger(limit)||limit<9||limit>256||!Number.isFinite(ttl)||ttl<=0) throw new TypeError('invalid cache options');
    this.#fetch=fetchNeighborhood;this.#limit=limit;this.#ttl=ttl;this.#clock=clock;
  }
  reset(scope=null){this.#scope=scope;this.#epoch++;this.#snapshot++;this.#entries.clear();this.#pending.clear();}
  get size(){return this.#entries.size;}
  #key(x,y){return `${x}:${y}`;}
  #valid(x,y){return Number.isInteger(x)&&Number.isInteger(y)&&x>=0&&y>=0&&x<32&&y<32;}
  #area(x,y){if(!this.#valid(x,y))throw new RangeError('invalid chunk');const result=[];for(let j=Math.max(0,y-1);j<=Math.min(31,y+1);j++)for(let i=Math.max(0,x-1);i<=Math.min(31,x+1);i++)result.push(this.#key(i,j));return result;}
  #read(k){const e=this.#entries.get(k);if(!e||e.until<=this.#clock()){this.#entries.delete(k);return null;}this.#entries.delete(k);this.#entries.set(k,e);return e.chunk;}
  #put(k,chunk){this.#entries.delete(k);this.#entries.set(k,{chunk,until:this.#clock()+this.#ttl});while(this.size>this.#limit)this.#entries.delete(this.#entries.keys().next().value);}
  // Capture at request dispatch, not when a response arrives.
  ticket(){if(this.#scope===null)throw new Error('no active account');return this.#epoch;}
  applyDelta(delta,ticket){
    if(this.#scope===null||ticket!==this.#epoch)throw new Error('stale scope');
    if(delta?.world_version!==1||!Array.isArray(delta.visited)||delta.visited.length>1024)throw new Error('invalid delta');
    const groups=new Map();
    for(const id of delta.visited){
      if(!Number.isInteger(id)||id<0||id>=1000000)throw new Error('invalid cell');
      const x=Math.floor((id%1000)/32),y=Math.floor(Math.floor(id/1000)/32),k=this.#key(x,y);
      if(!groups.has(k))groups.set(k,[]);groups.get(k).push(id);
    }
    // Never create a supposedly complete chunk from a partial delta.
    // Cancel pending snapshots for uncached/evicted chunks by advancing epoch.
    // Preserve existing complete chunks and their original expiry.
    for(const [k,ids] of groups){const e=this.#entries.get(k);if(!e)continue;
      const cells=Object.freeze([...new Set([...e.chunk.cells,...ids])].sort((a,b)=>a-b));
      this.#entries.set(k,{...e,chunk:Object.freeze({...e.chunk,cells})});
    }
    if(groups.size){this.#snapshot++;this.#pending.clear();}
    return this.#epoch;
  }
  invalidate(){this.reset(this.#scope);}
  async load(x,y){
    if(this.#scope===null)throw new Error('no active account');
    const keys=this.#area(x,y), epoch=this.#snapshot, center=this.#key(x,y);
    const cached=keys.map(k=>this.#read(k));if(cached.every(Boolean))return cached;
    if(this.#pending.has(center))return this.#pending.get(center);
    const promise=Promise.resolve().then(()=>{if(epoch!==this.#snapshot)throw new Error('stale scope');return this.#fetch(x,y);}).then(response=>{
      if(epoch!==this.#snapshot)throw new Error('stale scope');
      if(response?.world_version!==1||response.x!==x||response.y!==y||!Array.isArray(response.chunks)||response.chunks.length!==keys.length)throw new Error('invalid response');
      const seen=new Map();
      for(const c of response.chunks){const k=this.#key(c.x,c.y);if(c.world_version!==1||!keys.includes(k)||seen.has(k)||!Array.isArray(c.cells)||c.cells.length>1024)throw new Error('invalid chunk response');
        let prev=-1;for(const id of c.cells){if(!Number.isInteger(id)||id<=prev||id<0||id>=1000000||Math.floor((id%1000)/32)!==c.x||Math.floor(Math.floor(id/1000)/32)!==c.y)throw new Error('invalid cell');prev=id;}
        seen.set(k,Object.freeze({world_version:1,x:c.x,y:c.y,cells:Object.freeze([...c.cells])}));
      }
      // Visited cells are monotonic within one account/world; union overlapping responses.
      for(const [k,c] of seen){const prior=this.#entries.get(k)?.chunk;const merged=prior?Object.freeze({...c,cells:Object.freeze([...new Set([...prior.cells,...c.cells])].sort((a,b)=>a-b))}):c;this.#put(k,merged);seen.set(k,merged);}
      return keys.map(k=>seen.get(k));
    }).finally(()=>{if(this.#pending.get(center)===promise)this.#pending.delete(center);});
    this.#pending.set(center,promise);return promise;
  }
}
