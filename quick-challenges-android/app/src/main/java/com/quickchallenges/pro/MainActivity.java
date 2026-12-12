package com.quickchallenges.pro;

import android.app.Activity;
import android.os.Bundle;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.AdSize;
import com.google.android.gms.ads.AdView;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;

public class MainActivity extends Activity {
    private WebView webView;
    private AdView banner;
    private InterstitialAd interstitial;
    private RewardedAd rewarded;

    // Google sample IDs are used only until the real Interstitial and Rewarded IDs are supplied.
    private static final String INTERSTITIAL_ID = "ca-app-pub-5302844085185120/7322168699";
    private static final String REWARDED_ID = "ca-app-pub-5302844085185120/3769936496";
    private static final String BANNER_ID = "ca-app-pub-5302844085185120/8092324888";
    private static final String GAME_URL = "https://yoursmartsite-com.github.io/Salary-portal/arcade/";

    @Override public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        MobileAds.initialize(this, status -> {});
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        webView = new WebView(this);
        webView.getSettings().setJavaScriptEnabled(true);
        webView.getSettings().setDomStorageEnabled(true);
        webView.setWebChromeClient(new WebChromeClient());
        webView.setWebViewClient(new WebViewClient());
        webView.addJavascriptInterface(new AdBridge(), "NativeAdMob");
        root.addView(webView, new LinearLayout.LayoutParams(-1, 0, 1f));
        banner = new AdView(this);
        banner.setAdSize(AdSize.BANNER);
        banner.setAdUnitId(BANNER_ID);
        root.addView(banner, new LinearLayout.LayoutParams(-1, -2));
        setContentView(root);
        banner.loadAd(new AdRequest.Builder().build());
        loadInterstitial();
        loadRewarded();
        webView.loadUrl(GAME_URL);
    }

    private void loadInterstitial() {
        InterstitialAd.load(this, INTERSTITIAL_ID, new AdRequest.Builder().build(),
            new InterstitialAdLoadCallback() {
                @Override public void onAdLoaded(InterstitialAd ad) { interstitial = ad; }
                @Override public void onAdFailedToLoad(LoadAdError error) { interstitial = null; }
            });
    }
    private void loadRewarded() {
        RewardedAd.load(this, REWARDED_ID, new AdRequest.Builder().build(),
            new RewardedAdLoadCallback() {
                @Override public void onAdLoaded(RewardedAd ad) { rewarded = ad; }
                @Override public void onAdFailedToLoad(LoadAdError error) { rewarded = null; }
            });
    }
    private void runJs(String js) {
        runOnUiThread(() -> { if (webView != null) webView.evaluateJavascript(js, null); });
    }
    private class AdBridge {
        @JavascriptInterface public void showBanner() { runOnUiThread(() -> banner.setVisibility(View.VISIBLE)); }
        @JavascriptInterface public void hideBanner() { runOnUiThread(() -> banner.setVisibility(View.GONE)); }
        @JavascriptInterface public void showInterstitial() {
            runOnUiThread(() -> {
                if (interstitial == null) { runJs("window.__qcInterstitialDone&&window.__qcInterstitialDone()"); loadInterstitial(); return; }
                interstitial.setFullScreenContentCallback(new FullScreenContentCallback() {
                    @Override public void onAdDismissedFullScreenContent() { interstitial = null; loadInterstitial(); runJs("window.__qcInterstitialDone&&window.__qcInterstitialDone()"); }
                    @Override public void onAdFailedToShowFullScreenContent(com.google.android.gms.ads.AdError e) { interstitial = null; loadInterstitial(); runJs("window.__qcInterstitialDone&&window.__qcInterstitialDone()"); }
                });
                interstitial.show(MainActivity.this);
            });
        }
        @JavascriptInterface public void showRewarded() {
            runOnUiThread(() -> {
                if (rewarded == null) { runJs("window.__qcRewardUnavailable&&window.__qcRewardUnavailable()"); loadRewarded(); return; }
                rewarded.setFullScreenContentCallback(new FullScreenContentCallback() {
                    @Override public void onAdDismissedFullScreenContent() { rewarded = null; loadRewarded(); }
                    @Override public void onAdFailedToShowFullScreenContent(com.google.android.gms.ads.AdError e) { rewarded = null; loadRewarded(); runJs("window.__qcRewardUnavailable&&window.__qcRewardUnavailable()"); }
                });
                rewarded.show(MainActivity.this, item -> runJs("window.__qcRewardEarned&&window.__qcRewardEarned()"));
            });
        }
    }
    @Override public void onBackPressed() {
        if (webView == null) { super.onBackPressed(); return; }
        webView.evaluateJavascript(
            "(function(){" +
            "var result=document.getElementById('resultModal');" +
            "if(result&&result.classList.contains('open')){if(typeof closeResultAndHub==='function')closeResultAndHub();else result.classList.remove('open');return 'handled';}" +
            "var profile=document.getElementById('profileModal');" +
            "if(profile&&profile.classList.contains('open')){if(typeof closeProfileModal==='function')closeProfileModal();else profile.classList.remove('open');return 'handled';}" +
            "if(typeof activeGameId!=='undefined'&&activeGameId&&typeof exitGame==='function'){exitGame();return 'handled';}" +
            "var current=document.querySelector('.nav-tabs .tab-btn.active');" +
            "if(current&&current.dataset.tab!=='games'&&typeof switchTab==='function'){switchTab('games');return 'handled';}" +
            "return 'finish';" +
            "})()",
            value -> { if ("\"finish\"".equals(value)) MainActivity.super.onBackPressed(); }
        );
    }
    @Override protected void onPause() { if (banner != null) banner.pause(); super.onPause(); }
    @Override protected void onResume() { super.onResume(); if (banner != null) banner.resume(); }
    @Override protected void onDestroy() { if (banner != null) banner.destroy(); if (webView != null) webView.destroy(); super.onDestroy(); }
}
