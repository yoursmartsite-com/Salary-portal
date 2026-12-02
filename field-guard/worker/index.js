const cors = (origin, env) => ({
  "Access-Control-Allow-Origin": origin && origin === env.ALLOWED_ORIGIN ? origin : (origin ? "null" : "*"),
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Authorization, Content-Type",
  "Vary": "Origin"
});
const json = (data, status, headers) => new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json", ...headers } });
function b64url(input) { const bytes=typeof input==="string"?new TextEncoder().encode(input):input;let binary="";bytes.forEach(b=>binary+=String.fromCharCode(b));return btoa(binary).replace(/=/g,"").replace(/\+/g,"-").replace(/\//g,"_"); }
function pemToBytes(pem) { const body=pem.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g,"");const binary=atob(body);return Uint8Array.from(binary,c=>c.charCodeAt(0)); }
async function serviceAccessToken(env) {
 const now=Math.floor(Date.now()/1000),header=b64url(JSON.stringify({alg:"RS256",typ:"JWT"})),claims=b64url(JSON.stringify({iss:env.SERVICE_ACCOUNT_EMAIL,scope:"https://www.googleapis.com/auth/identitytoolkit https://www.googleapis.com/auth/datastore",aud:"https://oauth2.googleapis.com/token",iat:now,exp:now+3600})),unsigned=header+"."+claims;
 const key=await crypto.subtle.importKey("pkcs8",pemToBytes(env.SERVICE_ACCOUNT_PRIVATE_KEY),{name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"},false,["sign"]);
 const signature=await crypto.subtle.sign("RSASSA-PKCS1-v1_5",key,new TextEncoder().encode(unsigned));
 const response=await fetch("https://oauth2.googleapis.com/token",{method:"POST",headers:{"Content-Type":"application/x-www-form-urlencoded"},body:new URLSearchParams({grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion:unsigned+"."+b64url(new Uint8Array(signature))})});
 const data=await response.json();if(!response.ok||!data.access_token)throw new Error("تعذر الحصول على صلاحية الخادم");return data.access_token;
}
async function googleRequest(url,token,options={}) {
 const response=await fetch(url,{...options,headers:{Authorization:"Bearer "+token,"Content-Type":"application/json",...(options.headers||{})}});
 const data=await response.json().catch(()=>({}));if(!response.ok)throw new Error(data.error?.message||"فشل طلب Google");return data;
}
async function idTokenUser(idToken,env) {
 const r=await fetch("https://identitytoolkit.googleapis.com/v1/accounts:lookup?key="+encodeURIComponent(env.FIREBASE_API_KEY),{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({idToken})});
 const d=await r.json();if(!r.ok||!d.users?.[0]?.localId)throw new Error("unauthorized");return d.users[0].localId;
}
async function sha256(value){const digest=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(value));return Array.from(new Uint8Array(digest),b=>b.toString(16).padStart(2,"0")).join("");}
export default {
 async fetch(request,env) {
  const origin=request.headers.get("Origin")||"",headers=cors(origin,env);
  if(request.method==="OPTIONS")return new Response(null,{status:204,headers});
  if(origin&&origin!==env.ALLOWED_ORIGIN)return json({error:"origin_not_allowed"},403,headers);
  if(request.method!=="POST")return json({error:"method_not_allowed"},405,headers);
  try {
   const body=await request.json(),action=String(body.action||"");
   if(action==="registerWorker") {
    const authHeader=request.headers.get("Authorization")||"",idToken=authHeader.startsWith("Bearer ")?authHeader.slice(7):"";
    if(!idToken)return json({error:"unauthorized"},401,headers);
    const callerUid=await idTokenUser(idToken,env),uid=String(body.uid||""),nationalId=String(body.nationalId||"");
    if(!uid||!/^\d{14}$/.test(nationalId))return json({error:"invalid_input",message:"بيانات العامل غير صحيحة"},400,headers);
    const access=await serviceAccessToken(env),base="https://firestore.googleapis.com/v1/projects/"+env.FIREBASE_PROJECT_ID+"/databases/(default)/documents/";
    const admin=await googleRequest(base+"admins/"+encodeURIComponent(callerUid),access),af=admin.fields||{},role=af.role?.stringValue||"";
    if(af.active?.booleanValue!==true||!["owner","admin","manager"].includes(role))return json({error:"forbidden"},403,headers);
    const employee=await googleRequest(base+"employees/"+encodeURIComponent(uid),access),ef=employee.fields||{};
    if(role==="manager"&&ef.managerUid?.stringValue!==callerUid)return json({error:"forbidden_worker_scope"},403,headers);
    if(ef.status?.stringValue!=="active"||ef.active?.booleanValue!==true)return json({error:"worker_not_active",message:"يجب أن يكون العامل نشطًا قبل تسجيل الرقم القومي"},400,headers);
    const hash=await sha256(nationalId),doc={fields:{uid:{stringValue:uid},workerCode:{stringValue:ef.workerCode?.stringValue||""},activated:{booleanValue:false},createdAt:{timestampValue:new Date().toISOString()}}};
    await googleRequest(base+"worker_activation/"+hash+"?currentDocument.exists=false&updateMask.fieldPaths=uid&updateMask.fieldPaths=workerCode&updateMask.fieldPaths=activated&updateMask.fieldPaths=createdAt",access,{method:"PATCH",body:JSON.stringify(doc)});
    return json({success:true},200,headers);
   }
   if(action==="activateWorker") {
    const nationalId=String(body.nationalId||""),password=String(body.password||"");
    if(!/^\d{14}$/.test(nationalId)||password.length<6||password.length>128)return json({error:"invalid_input",message:"راجع الرقم القومي وكلمة المرور (6 أحرف على الأقل)."},400,headers);
    const access=await serviceAccessToken(env),base="https://firestore.googleapis.com/v1/projects/"+env.FIREBASE_PROJECT_ID+"/databases/(default)/documents/";
    const hash=await sha256(nationalId),activation=await googleRequest(base+"worker_activation/"+hash,access),fields=activation.fields||{};
    if(fields.activated?.booleanValue===true)return json({error:"already_activated",message:"تم إنشاء كلمة مرور لهذا الرقم القومي من قبل. استخدم الكود الوظيفي لتسجيل الدخول."},409,headers);
    const uid=fields.uid?.stringValue||"",workerCode=fields.workerCode?.stringValue||"";
    if(!uid||!workerCode)return json({error:"invalid_activation",message:"الرقم القومي غير مسجل لدى المشرف."},404,headers);
    const employee=await googleRequest(base+"employees/"+encodeURIComponent(uid),access),ef=employee.fields||{};
    if(ef.active?.booleanValue!==true||ef.status?.stringValue!=="active")return json({error:"worker_inactive",message:"حساب العامل غير نشط. راجع المشرف."},403,headers);
    await googleRequest("https://identitytoolkit.googleapis.com/v1/projects/"+encodeURIComponent(env.FIREBASE_PROJECT_ID)+"/accounts:update",access,{method:"POST",body:JSON.stringify({localId:uid,password,returnSecureToken:false})});
    await googleRequest(base+"worker_activation/"+hash+"?updateMask.fieldPaths=activated&updateMask.fieldPaths=activatedAt",access,{method:"PATCH",body:JSON.stringify({fields:{activated:{booleanValue:true},activatedAt:{timestampValue:new Date().toISOString()}}})});
    return json({success:true,workerCode},200,headers);
   }
   return json({error:"unknown_action"},400,headers);
  } catch(error) {
   const message=error.message||"حدث خطأ بالخادم";
   if(message==="unauthorized")return json({error:"unauthorized",message:"تعذر التحقق من جلسة المشرف."},401,headers);
   if(message.includes("Not found")||message.includes("NOT_FOUND"))return json({error:"not_found",message:"الرقم القومي غير مسجل لدى المشرف."},404,headers);
   return json({error:"server_error",message},500,headers);
  }
 }
};
