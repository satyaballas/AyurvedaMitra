# AyurvedaMitra (personal app)

AyurvedaMitra is a hobby Android app that suggests your next meal, grounded in Ayurveda. You log what you ate today, the app shows your daily nutrition totals, and **"What should I eat next?"** suggests three dishes. Each suggestion comes with an explanation and the Ayurvedic rules it relied on, each rule with its source.

This app is separate from the Master's research. It reuses the domain ideas but not the evaluation design.

> General wellness suggestions only, not medical advice. Prakriti is an **estimate from a short self-assessment questionnaire**, not a diagnosis.
> The nutrition values and Ayurvedic rules in `data/` are **drafts**. See [Data status](#data-status).

## Screenshots

| Today | Food balance (Triguna) | What next |
|:---:|:---:|:---:|
| <img src="docs/screenshots/CalorieIntake.jpeg" width="240" alt="Today: calories eaten and left"> | <img src="docs/screenshots/AyurvedaBalance.jpeg" width="240" alt="Calming, stimulating and heavy balance with a next-meal tip"> | <img src="docs/screenshots/NextMealSuggestion.jpeg" width="240" alt="Next meal suggestion with reasons"> |

| Add a meal | Protein, carbs and fat | Six tastes | My week |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/AddMeal.jpeg" width="180" alt="Add a meal by text, photo or tapping a dish"> | <img src="docs/screenshots/ProteinTrack.jpeg" width="180" alt="What your food was made of"> | <img src="docs/screenshots/TasteTracker.jpeg" width="180" alt="Six tastes chart"> | <img src="docs/screenshots/WeeklyReport.jpeg" width="180" alt="Weekly energy and protein"> |

## Layout

```
app/
  data/            canonical food catalogue (foods.json) and Ayurvedic rule base (rules.json)
  backend/         Python FastAPI + LangGraph service
  mobile/          Flutter Android app (catalogue + meal log in on-device SQLite)
  tools/           sync_data.ps1: copies data/foods.json into mobile/assets
  docs/screenshots app screenshots used in this README
```

## How a suggestion is made

The Android app calls `POST /recommend` with three things: the profile, today's meals, and the local time. The backend runs a LangGraph pipeline:

1. **Orchestrator.** Works out the next meal slot from the time and the meals already logged, and the season (ritu) from the month.
2. **Nutrition tool (deterministic).** Adds up today's intake from the catalogue and finds what remains of the day. It then sets an energy and protein target for this slot.
3. **Ayurveda retrieval.** Picks the rules that apply to the user's self-reported Prakriti, the meal slot and the season. It also works out today's **triguna balance** (energy share of sattvic, rajasic and tamasic food eaten so far). When the day leans rajasic or tamasic, the GUNA rules lift sattvic dishes and push down more of the same.
4. **Recommender.** Applies the hard constraints in code: allergies, diet (vegetarian, eggetarian, vegan, Jain), foods to avoid, and viruddha ahara (incompatible food pairs) with recent meals. It then ranks the remaining dishes by nutrition fit, protein, matched rule weights and variety.
5. **Explainer.** A template explanation built from the computed numbers and matched rule ids. Set `AYURVEDAMITRA_LLM_EXPLAIN=1` to have Claude write it instead (structured JSON, checked by the validator).
6. **Validator (deterministic).** Re-checks the hard constraints. It rejects LLM text that contains medical-claim words, kcal figures that were not computed, or rule ids that did not match the dish. Rejected text is replaced by the template.

The response includes a step-by-step trace, which the app shows under "How this was worked out".

Meal logging and daily totals work **offline**: the catalogue is bundled into the app and stored in SQLite. Only the suggestion needs the backend.

## Prerequisites

| Tool | Notes |
|---|---|
| Python 3.10+ | `python --version` |
| Flutter SDK (stable) | Installed at `C:\flutter`. Add `C:\flutter\bin` to PATH. |
| Android Studio + SDK | SDK at `%LOCALAPPDATA%\Android\Sdk`, with an emulator (for example `Pixel_8`). |
| Claude API access (optional) | Run `ant auth login`, or put `AA_KEY` (your Claude API key) in `backend/.env`. Without it the app still works, with template explanations. |

## 1. Run the backend

```powershell
cd app\backend
python -m venv .venv
.venv\Scripts\pip install -r requirements.txt
copy .env.example .env    # then add AA_KEY, or use `ant auth login`
.venv\Scripts\python -m uvicorn ayurvedamitra.main:app --host 0.0.0.0 --port 8000
```

- Check it at http://localhost:8000/docs.
- Run the tests with `.venv\Scripts\python -m pytest -q`.
- `--host 0.0.0.0` lets a real phone on the same Wi-Fi reach the backend. Windows Firewall may ask you to allow Python.

Settings in `backend/.env`:

| Variable | Default | Meaning |
|---|---|---|
| `AA_KEY` | (none) | Claude API key (the old name `ANTHROPIC_API_KEY` also works). Not needed after `ant auth login`. |
| `AYURVEDAMITRA_MODEL` | `claude-haiku-5-5` | Model for meal parsing, photo recognition and (optional) explanations |
| `AYURVEDAMITRA_LLM_EXPLAIN` | `0` | Set to `1` to have Claude write suggestion explanations (one extra call per Suggest refresh) |
| `AYURVEDAMITRA_USE_LLM` | `1` | Set to `0` to never call Claude (offline matching, template explanations) |

**Keeping the Claude bill low.** By default Claude is called only when you log a meal by typing or by photo, never when you open Suggest. Each call uses the cheapest current model (Haiku 5.5) with thinking off, low effort, a capped output length, and photos shrunk to 768 px on the phone before upload.

## 2. Run the Android app

Connect a device in one of these ways, then forward the backend port to it and run the app:

- **Phone over Wi-Fi (Android 11+).** Turn on **Developer options → Wireless debugging**. Run `adb pair <ip>:<pairing port>` with the 6-digit code, then `adb connect <ip>:<port>` with the address shown on the main Wireless debugging screen.
- **Phone over USB.** Turn on USB debugging, set USB mode to **File transfer**, and accept the prompt on the phone.
- **Emulator.** Run `flutter emulators --launch Pixel_8`.

```powershell
cd app\mobile
flutter pub get
adb reverse tcp:8000 tcp:8000
flutter run
```

- `adb` is in `%LOCALAPPDATA%\Android\Sdk\platform-tools`.
- The app's default backend address is `http://127.0.0.1:8000`. It works on any device where `adb reverse` is set.
- Run `adb reverse` again each time the device reconnects.
- Without adb (a phone on its own over Wi-Fi), open **Profile → Server**, enter `http://<your PC's LAN IP>:8000`, and tap **Test**.
- To build an installable APK, run `flutter build apk --debug`. The APK ends up in `build\app\outputs\flutter-apk\`.

## 3. Try the end-to-end flow

1. **Profile.** Set a goal, allergies, diet and self-reported Prakriti, then tap **Save**.
2. **Today → Log meal.** Search "poha", tap it, pick the servings and slot, and add it. The totals update straight away, even offline.
3. **What should I eat next?** You get three dishes with nutrition, an explanation and rule chips. Tap a chip to see the rule's text and source.

## 4. Deploy the backend to Vercel (optional)

The repo root is set up for Vercel's FastAPI support: the root `app.py` exposes the app from `backend/ayurvedamitra`, and the root `requirements.txt` lists the runtime packages. The project's Root Directory must be the repo root (left empty), so that `data/` is deployed too.

1. Create a secret app token (keep it private; you will type it into the app too):
   ```powershell
   -join ((48..57)+(65..90)+(97..122) | Get-Random -Count 32 | % {[char]$_})
   ```
2. At vercel.com, sign in with GitHub, then **Add New → Project → AyurvedaMitra**. Leave **Root Directory** empty (the repo root). The framework preset will be FastAPI.
3. Under **Environment Variables**, add:
   - `AA_KEY`: your Claude key.
   - `AYURVEDAMITRA_APP_TOKEN`: the token from step 1. **Required.** Without it, anyone who finds the URL can use your Claude key.
4. Deploy, then open `https://<project>.vercel.app/health`. It should show `{"status":"ok"}`.
5. In the app, go to **Profile**, set **Backend address** to `https://<project>.vercel.app` and **App token** to the token, then tap **Test**.

On Vercel the recommendation log is written to `/tmp` and is lost between cold starts; it is a debugging aid only.

## 5. Sign-in and online history (Supabase)

People sign in with their email, no password: they tap the link in the sign-in email on their phone, and the app opens signed in. Their profile, Prakriti answers and a compact meal history (one small row per dish, no photos) are copied to Supabase, so they come back on a new phone. The phone keeps working offline and copies changes when it can.

1. Create a free project at supabase.com (region: Asia-Pacific).
2. In **SQL Editor**, run `supabase/schema.sql`. Row-level security means each person sees only their own rows, and the anonymous role has no access.
3. In **Authentication → URL Configuration**, set the Site URL and add a Redirect URL: `com.ayurvedamitra.ayurvedamitra://login-callback`. This is what makes the email link open the app.
   - Optional: to send a typed code instead, connect your own email service (**Emails → SMTP Settings**) and add `{{ .Token }}` to the *Magic link* email. The app accepts 6-10 digit codes too. Supabase's built-in email sends only a few emails per hour.
4. Add `SUPABASE_URL` and `SUPABASE_ANON_KEY` to Vercel's environment variables. The backend then accepts signed-in users (it checks each session with Supabase), so the app needs no shared token.
5. Copy `mobile/app_config.example.json` to `mobile/app_config.json` (git-ignored), fill in the same two values, and build:
   ```powershell
   flutter build apk --release --dart-define-from-file=app_config.json
   ```

Without these values the app runs fully on the phone, with no sign-in. Server settings never appear in the app; for testing, tap the line at the bottom of **Me** seven times.

## Data status

- **Nutrition (`data/foods.json`)**
  - The 44 dishes have approximate, hand-entered per-serving values, marked `nutrition_source: "approx-unverified"`.
  - They are **not** ICMR-NIN IFCT 2017 values. Replace them with IFCT 2017 recipe-based values, then set `nutrition_source` to `IFCT2017`.
  - After editing, bump `catalogue_version` and run `tools\sync_data.ps1`.
- **Ayurvedic rules (`data/rules.json`)**
  - There are 31 draft rules: Prakriti, time of day, season, viruddha ahara, and triguna (GUNA-01..05).
  - Each rule names the classical text and chapter it is usually attributed to. Some sources still say "reviewer to add the exact reference".
  - All are `review_status: "draft"` until your practitioner friend reviews them. Please also check the attributes in `foods.json` (virya, guna, rasa, tags).
- **Triguna (`ayurveda.triguna` in `foods.json`)**
  - Every dish is classed sattvic, rajasic or tamasic, with a short reason, following a common reading of Bhagavad Gita 17.8-10. Traditions differ (for example on fermented foods, onion-garlic and curd), so this is a draft for practitioner review.
  - A day counts as balanced when at least half its energy is sattvic and under a quarter is tamasic. AI-estimated dishes get a class from Claude; dishes you enter yourself can be classed by you.
- **Seasons.** These use an approximate two-months-per-ritu mapping of the calendar.

## Not built yet (later)

- Logging meals from a food photo
- Sleep and activity input
- Syncing the meal history to the backend
- More dishes, and combo meals (for example rice + dal)
