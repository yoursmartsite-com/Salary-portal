import { initializeApp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js";
import { getAuth, signInAnonymously, onAuthStateChanged } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";
import { getDatabase, ref, set, get, query, orderByChild, limitToLast } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-database.js";
import { firebaseConfig } from "./firebase-config.js";

const statusEl = () => document.getElementById("cloudStatus");
function status(message, color = "#94a3b8") {
  const el = statusEl();
  if (el) { el.textContent = message; el.style.color = color; }
}

const required = ["apiKey", "authDomain", "databaseURL", "projectId", "appId"];
const configReady = firebaseConfig &&
  required.every(key => typeof firebaseConfig[key] === "string" && firebaseConfig[key].trim()) &&
  firebaseConfig.projectId !== "play-with-friends-com";

if (!configReady) {
  // لا تتصل بقاعدة لمّة بالخطأ. اللعب الفردي والحفظ المحلي يظلان يعملان.
  status("اللعب الفردي يعمل — يلزم ربط Firebase مستقل لتفعيل المتصدرين والمزامنة", "#fbbf24");
} else {
  let uid = null;
  let queued = null;
  let saving = false;
  const app = initializeApp(firebaseConfig, "quick-challenges-pro");
  const auth = getAuth(app);
  const db = getDatabase(app);

  function publicPlayer(state) {
    const scores = state.bestScores && typeof state.bestScores === "object" ? state.bestScores : {};
    return {
      name: String(state.name || "لاعب").slice(0, 18),
      avatar: String(state.avatar || "😎").slice(0, 8),
      level: Math.max(1, Number(state.level) || 1),
      bestScore: Object.values(scores).reduce((max, value) => Math.max(max, Number(value) || 0), 0),
      roundsPlayed: Math.max(0, Number(state.roundsPlayed) || 0),
      updatedAt: Date.now()
    };
  }

  async function flush() {
    if (!uid || !queued || saving) return;
    saving = true;
    const snapshot = queued;
    queued = null;
    try {
      const player = publicPlayer(snapshot);
      await Promise.all([
        set(ref(db, "arcade/playerPrivate/" + uid), snapshot),
        set(ref(db, "arcade/leaderboard/" + uid), player)
      ]);
      status("متصل — تمت مزامنة بياناتك", "#22c55e");
    } catch (error) {
      console.error("Quick Challenges Firebase save:", error);
      if (!queued) queued = snapshot;
      status("تعذر الحفظ السحابي — راجع قواعد Firebase", "#f59e0b");
    } finally {
      saving = false;
      // لا نكرر المحاولة بلا نهاية عند رفض الصلاحيات؛ تُعاد مع الحفظ التالي.
      if (queued && uid && queued !== snapshot) flush();
    }
  }

  function save(state) {
    try {
      queued = JSON.parse(JSON.stringify(state));
      flush();
    } catch (error) {
      console.error("Quick Challenges state serialization:", error);
      status("تعذر تجهيز بيانات المزامنة", "#ef4444");
    }
  }

  async function loadLeaderboard() {
    try {
      const leaderboardQuery = query(
        ref(db, "arcade/leaderboard"),
        orderByChild("bestScore"),
        limitToLast(30)
      );
      const snapshot = await get(leaderboardQuery);
      const list = document.getElementById("leaderboardList");
      if (!list) return;
      if (!snapshot.exists()) {
        list.innerHTML = '<div class="row-item"><div class="row-info"><div class="row-title">لسه مفيش نتائج</div><div class="row-sub">كن أول لاعب يظهر في المتصدرين.</div></div></div>';
        return;
      }
      const rows = Object.values(snapshot.val() || {})
        .sort((a, b) => (Number(b.bestScore) || 0) - (Number(a.bestScore) || 0));
      list.innerHTML = "";
      rows.forEach((player, index) => {
        const item = document.createElement("div");
        item.className = "row-item";
        item.innerHTML = '<div class="row-info"><div class="row-title"></div><div class="row-sub"></div></div><div class="pill gold"></div>';
        item.querySelector(".row-title").textContent = "#" + (index + 1) + " — " + String(player.name || "لاعب").slice(0, 18);
        item.querySelector(".row-sub").textContent = "المستوى " + (Number(player.level) || 1);
        item.querySelector(".pill").textContent = (Number(player.bestScore) || 0) + " نقطة";
        list.appendChild(item);
      });
    } catch (error) {
      console.error("Quick Challenges leaderboard:", error);
      status("تعذر تحميل المتصدرين — راجع قواعد Firebase", "#f59e0b");
    }
  }

  window.ArcadeCloud = { save, loadLeaderboard };

  onAuthStateChanged(auth, user => {
    if (!user) {
      uid = null;
      status("جارٍ تسجيل الدخول للسحابة…");
      return;
    }
    uid = user.uid;
    status("تم تسجيل الدخول — جارٍ مزامنة بياناتك");
    flush();
    loadLeaderboard();
  }, error => {
    console.error("Quick Challenges Firebase auth state:", error);
    status("تعذر التحقق من تسجيل الدخول إلى Firebase", "#ef4444");
  });

  signInAnonymously(auth).catch(error => {
    console.error("Quick Challenges anonymous auth:", error);
    status(
      error.code === "auth/operation-not-allowed"
        ? "فعّل تسجيل الدخول المجهول Anonymous في Firebase Authentication"
        : "تعذر تسجيل الدخول إلى Firebase — راجع إعدادات المشروع",
      "#ef4444"
    );
  });
}
