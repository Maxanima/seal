// Public metadata only. Never place secrets or private contact information here.
export function contactConfig({operator='',email='',address=''}={}){
 if(typeof operator!=='string'||typeof email!=='string'||typeof address!=='string')throw Error('Invalid public contact configuration');
 operator=operator.trim();email=email.trim();address=address.trim();if(address.length>500||/[\x00-\x1f\x7f]/u.test(address))throw Error('Invalid PUBLIC_OPERATOR_ADDRESS');
 if(operator.length>160||/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/u.test(operator))throw Error('Invalid PUBLIC_OPERATOR_NAME');
 // Deliberately restrict to ordinary ASCII mailbox addresses; no URI parameters or header injection.
 if(email&&(email.length>254||!/^[A-Za-z0-9_+.-]{1,64}@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$/.test(email)||email.split('@')[0].startsWith('.')||email.split('@')[0].endsWith('.')||email.includes('..')||email.split('@')[1].split('.').some(x=>x.length>63)))throw Error('Invalid PUBLIC_SUPPORT_EMAIL');
 return Object.freeze(address?{operator,email,address}:{operator,email});
}
const escape=s=>s.replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
export function contactDetails(config){
 const c=contactConfig(config);
 return '<h2>Operator</h2><p>'+(c.operator?escape(c.operator):'Formal operator details have not yet been published.')+'</p>'+(c.address?'<h2>Business address</h2><p>'+escape(c.address)+'</p>':'')+'<h2>Contact without signing in</h2>'+(c.email?'<p>Email: <a href="mailto:'+escape(c.email)+'">'+escape(c.email)+'</a></p><p>Use this address for access problems, account appeals, privacy requests and private security reports. Send only the information needed for the request.</p>':'<p class="notice">An independent contact address has not yet been configured for this beta. If you can sign in, use Profile → Settings → Support. The operator must establish an accessible contact route before wider launch.</p>');
}
