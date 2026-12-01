// Accept only a direct private-chat command from the sending user; never echo user content.
export function paymentSupportMessage(update){
 const m=update?.message;
 return !!m&&m.chat?.type==='private'&&Number.isSafeInteger(m.chat.id)&&m.chat.id>0&&m.from?.id===m.chat.id&&typeof m.text==='string'&&/^\/paysupport(?:@[A-Za-z0-9_]{5,32})?\s*$/i.test(m.text);
}
