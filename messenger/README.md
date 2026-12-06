# Messenger — independent app area

This is a standalone Telegram-inspired messaging PWA in `/messenger/`, using the existing Firebase project `perfumes-12f57`. It does not change the perfume store's existing pages.

## Current implementation
- Phone sign-in flow using Firebase Authentication SMS OTP and reCAPTCHA.
- User profile bootstrap and SHA-256 phone lookup index under `messenger/`.
- Basic one-to-one chat shell, real-time message listener and message sending.
- Installable PWA shell.

## Required before real users can use it
1. In Firebase Console → Authentication → Sign-in method, enable **Phone**.
2. Add the exact deployed website hostname to Authentication → Settings → Authorized domains.
3. Publish the app over HTTPS (GitHub Pages can serve this folder if Pages is already configured).
4. Merge the rules below into the existing Realtime Database rules. Do not replace the entire database rules document blindly: this Firebase project is also used by the perfume store.
5. Test OTP delivery and two separate accounts before inviting users.

## Realtime Database rules — merge under the existing root `rules`
```json
"messenger": {
  "users": {
    "$uid": {
      ".read": "auth != null && auth.uid === $uid",
      ".write": "auth != null && auth.uid === $uid"
    }
  },
  "phoneIndex": {
    "$phoneHash": {
      ".read": "auth != null",
      ".write": "auth != null && newData.val() === auth.uid"
    }
  },
  "chats": {
    "$chatId": {
      ".read": "auth != null && data.child('members').child(auth.uid).val() === true",
      ".write": "auth != null && (data.child('members').child(auth.uid).val() === true || newData.child('members').child(auth.uid).val() === true)"
    }
  },
  "messages": {
    "$chatId": {
      ".read": "auth != null && root.child('messenger/chats').child($chatId).child('members').child(auth.uid).val() === true",
      "$messageId": {
        ".write": "auth != null && root.child('messenger/chats').child($chatId).child('members').child(auth.uid).val() === true && newData.child('sender').val() === auth.uid"
      }
    }
  },
  "userChats": {
    "$uid": {
      ".read": "auth != null && auth.uid === $uid",
      ".write": "auth != null && auth.uid === $uid"
    }
  }
}
```

These are starter rules for the current MVP and need a security review before public launch. Phone lookup is hashed client-side; it is not a substitute for rate limiting or abuse protection. Do not store sensitive content until production rules, moderation/reporting, account deletion, and backup/retention policies are completed.

## Important limitations
This first build is a working foundation, not a full Telegram replacement. Groups, channels, media uploads, voice/video calls, stories, push notifications, multi-device session management, end-to-end encrypted secret chats, and admin moderation are not implemented yet. SMS quotas/pricing and Firebase plan limits apply. Firebase Authentication users are shared at the project level with other apps in this Firebase project; app data itself is namespaced under `messenger/`.
