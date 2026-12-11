import { initializeApp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js";
import { getAuth, signInAnonymously, onAuthStateChanged } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";
import { getDatabase, ref, set, get, query, orderByChild, limitToLast } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-database.js";
import { firebaseConfig } from "./firebase-config.js";

const statusEl = () => document.getElementById("cloudStatus");
function status(message, color="#94a3b8") { const el=statusEl(); if(el){el.textContent=message;el.style.color=color;} }
let uid=null, db=null, queued=null, saving=false;
const app=initializeApp(firebaseConfig,"arcade-independent");
const auth=getAuth(app);
db=getDatabase(app);
function publicPlayer(s){return {name:String(s.name||"لاعب").slice(0,18),avatar:String(s.avatar||"😎"),level:Number(s.level)||1,bestScore:Object.values(s.bestScores||{}).reduce((a,b)=>Math.max(a,Number(b)||0),0),roundsPlayed:Number(s.roundsPlayed)||0,updatedAt:Date.now()};}
async function flush(){if(!uid||!queued||saving)return;saving=true;const snapshot=queued;queued=null;try{const p=publicPlayer(snapshot);await set(ref(db,"arcade/playerPrivate/"+uid),snapshot);await set(ref(db,"arcade/leaderboard/"+uid),p);status("متصل — تمت المزامنة"," #22c55e");}catch(e){console.error("Arcade Firebase save:",e);status("السحابة رفضت الحفظ — راجع قواعد RTDB"," #f59e0b");}finally{saving=false;if(queued)flush();}}
function save(state){queued=JSON.parse(JSON.stringify(state));flush();}
window.ArcadeCloud={save,loadLeaderboard};
onAuthStateChanged(auth,user=>{if(user){uid=user.uid;status("تم تسجيل الدخول — جارٍ مزامنة بياناتك");flush();loadLeaderboard();}else{uid=null;status("جارٍ تسجيل الدخول…");}});
signInAnonymously(auth).catch(e=>{console.error("Arcade Firebase auth:",e);status(e.code==="auth/operation-not-allowed"?"فعّل Anonymous في Firebase Authentication":"تعذر تسجيل الدخول إلى Firebase"," #ef4444");});
async function loadLeaderboard(){try{const q=query(ref(db,"arcade/leaderboard"),orderByChild("bestScore"),limitToLast(30));const snap=await get(q);if(!snap.exists())return;const rows=Object.values(snap.val()||{}).sort((a,b)=>(b.bestScore||0)-(a.bestScore||0));const list=document.getElementById("leaderboardList");if(!list)return;list.innerHTML="";rows.forEach((p,i)=>{const div=document.createElement("div");div.className="row-item";div.innerHTML='<div class="row-info"><div class="row-title"></div><div class="row-sub"></div></div><div class="pill gold"></div>';div.querySelector(".row-title").textContent="#"+(i+1)+" — "+(p.name||"لاعب");div.querySelector(".row-sub").textContent="المستوى "+(p.level||1);div.querySelector(".pill").textContent=(p.bestScore||0)+" نقطة";list.appendChild(div);});}catch(e){console.error("Arcade leaderboard:",e);status("تعذر قراءة المتصدرين — راجع قواعد RTDB"," #f59e0b");}}
