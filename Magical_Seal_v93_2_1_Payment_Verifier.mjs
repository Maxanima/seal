// External checkout only. Trusted chain adapter must independently establish finality,
// decode inbound internal message and verify successful execution. Never accept browser evidence.
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const hash=/^[0-9a-f]{64}$/;
const address=/^(0|-1):[0-9a-f]{64}$/;
export async function verifyPayment({orderId,txHash,loadOrder,readFinalizedTransaction,settle,merchantAddress}) {
 if (!uuid.test(orderId)||!hash.test(txHash)||!address.test(merchantAddress)) throw Error('invalid identifiers');
 const o=await loadOrder(orderId);
 if (!o||o.id!==orderId||o.network!=='mainnet'||o.recipient!==merchantAddress) throw Error('invalid order');
 const t=await readFinalizedTransaction({network:'mainnet',recipient:merchantAddress,hash:txHash});
 if (!t||t.finalized!==true||t.success!==true||t.internal!==true||t.bounced!==false||t.network!=='mainnet'||t.hash!==txHash||t.recipient!==merchantAddress||t.comment!==`MS:${orderId}`) throw Error('invalid chain evidence');
 if (typeof t.amountNano!=='string'||!/^\d+$/.test(t.amountNano)||typeof o.amount_nano!=='string'||!/^\d+$/.test(o.amount_nano)||BigInt(t.amountNano)!==BigInt(o.amount_nano)) throw Error('amount mismatch');
 const time=Date.parse(t.timestamp), start=Date.parse(o.created_at), end=Date.parse(o.expires_at);
 if (![time,start,end].every(Number.isFinite)||time<Math.floor(start/1000)*1000||time>end||time>Date.now()) throw Error('payment outside window');
 return settle({p_order:orderId,p_network:'mainnet',p_recipient:merchantAddress,p_amount:t.amountNano,p_hash:txHash,p_chain_time:new Date(time).toISOString()});
}
