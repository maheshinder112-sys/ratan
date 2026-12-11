# Hunt 🎯

Doston ke saath real-life hide & seek. Hunters ko map pe hiders ki location har 3 minute mein dikhti hai.

## Features
- Email se Sign up / Log in
- Game banao ya 5-letter code se join karo
- Teams: Hunters vs Hiders, 6 teams tak
- 4 modes: Classic, Shrinking Zone, Night Hunt (5 min ping), Infection (pakda gaya hider hunter ban jaata hai)
- Live map (OpenStreetMap), har 3 min location ping, hiders ko head start
- Hunter power-up: **Radar** (sab hiders ki location turant)
- Hider power-ups: **Ghost** (1 ping skip), **Decoy** (nakli location), **Freeze** (hunters ka map 1 min band)
- Hunter-nearby alert for hiders
- Pakadne ke liye 4-digit catch code (cheating nahi hogi)
- Levels: Rookie → Scout → Tracker → Hawk → **Super Hunter** → Legend Hunter, aur Rookie → Shadow → Ghost → Phantom → **Super Hider** → Invisible Legend
- Location sirf game ke dauraan share hoti hai. Game khatam ya Exit dabate hi band.

## APK kaise milegi
Har baar `main` branch pe code aata hai, GitHub Actions apne aap APK banata hai.
Repo ke **Releases** section mein `Hunt.apk` milegi — phone pe download karke install karo.

## Firebase setup (ek baar)
1. console.firebase.google.com → **Add project** → naam `hunt`
2. **Build → Authentication → Get started → Email/Password** enable karo
3. **Build → Firestore Database → Create database** (production mode, location asia-south1)
4. Firestore → **Rules** tab mein `firestore.rules` file ka text paste karke Publish
5. Project settings → **Add app → Android** → package name `com.learnandearn.hunt`
6. Wahan dikhne wale `apiKey`, `appId`, `messagingSenderId`, `projectId` ko `lib/firebase_config.dart` mein daalo
