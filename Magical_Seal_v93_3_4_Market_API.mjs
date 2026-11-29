// Server-only adapter. rpc(name,args) must use service_role; authenticate verifies opaque session.
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
export function createMarketAPI({authenticate,rpc}){return async(token,body)=>{
 const player=await authenticate(token);if(!uuid(player))throw Error('Unauthorized');
 if(body.op==='catalog')return rpc('market_catalog',{p_player:player,p_view:body.view??'explore',p_shape:body.shape||null,p_color:body.color||null,p_size:body.size?Number(body.size):null,p_class:body.class||null,p_sort:body.sort??'newest',p_offset:body.offset??0,p_limit:30});
 if(body.op==='action'&&uuid(body.request)&&uuid(body.id)&&['list','buy','cancel'].includes(body.kind)){
 const price=body.kind==='cancel'?null:body.price;
 if(price!==null&&(typeof price!=='string'||!/^\d{1,17}$/.test(price)||BigInt(price)<100000000n||BigInt(price)>10000000000000000n||BigInt(price)%1000000n!==0n))throw Error('Invalid price');
 if(body.kind!=='cancel'&&price===null)throw Error('Price required');
 return rpc('market_action',{p_player:player,p_request:body.request,p_kind:body.kind,p_id:body.id,p_price:price});
 }throw Error('Invalid market request');
};}
