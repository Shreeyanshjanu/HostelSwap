<div align="center">

<img src="https://img.icons8.com/fluency/96/room.png" width="88" alt="HostelSwap logo"/>

# HostelSwap

**Find a verified LPU student who wants your hostel room, and swap only when both of you agree.**

<a href="https://shreeyanshjanu.github.io/HostelSwap/"><img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=20&pause=1200&color=1F6F54&center=true&vCenter=true&width=560&lines=Post+the+room+you+have+%E2%86%92+the+room+you+want;Reciprocal+matching%2C+mutual+confirmation;Policy+answers+with+citations+from+LPU+documents" alt="Typing animation"/></a>

<a href="https://github.com/Shreeyanshjanu/HostelSwap/releases/download/v1.0.0/HostelSwap.apk"><img src="https://img.shields.io/badge/Download-APK%20v1.0.0-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Download APK"/></a>
<a href="https://shreeyanshjanu.github.io/HostelSwap/"><img src="https://img.shields.io/badge/Website-Live%20demo-1F6F54?style=for-the-badge&logo=githubpages&logoColor=white" alt="Website"/></a>
<a href="https://hostelswap-api.onrender.com/health"><img src="https://img.shields.io/badge/API-Render-46E3B7?style=for-the-badge&logo=render&logoColor=black" alt="API"/></a>

<a href="https://github.com/Shreeyanshjanu/HostelSwap/releases"><img src="https://img.shields.io/github/v/release/Shreeyanshjanu/HostelSwap?label=release&color=1F6F54" alt="Release"/></a>
<a href="https://github.com/Shreeyanshjanu/HostelSwap/releases"><img src="https://img.shields.io/github/downloads/Shreeyanshjanu/HostelSwap/total?color=3DDC84&label=downloads" alt="Downloads"/></a>
<img src="https://img.shields.io/website?url=https%3A%2F%2Fhostelswap-api.onrender.com%2Fhealth&label=backend&up_message=online&down_message=sleeping" alt="Backend status"/>
<img src="https://img.shields.io/badge/e2e%20checks-31%2F31-brightgreen" alt="Tests"/>
<img src="https://img.shields.io/github/last-commit/Shreeyanshjanu/HostelSwap?color=blue" alt="Last commit"/>

<br/><br/>

<img src="https://skillicons.dev/icons?i=flutter,dart,androidstudio,python,fastapi,firebase,githubactions,git&theme=dark" alt="Tech stack"/>

<sub>Flutter · Dart · Android · Python · FastAPI · Firebase · GitHub · Git, plus Groq LLM and Render hosting</sub>

</div>

> [!IMPORTANT]
> HostelSwap is a student project. It is **not** run by LPU, and it does **not** approve or carry out hostel allotment changes. Every swap has to be approved by LPU Residential Services.

---

## 📥 Download

| Platform | File | Link |
|:---:|:---:|:---:|
| <img src="https://img.icons8.com/color/48/android-os.png" width="28"/> Android 7.0+ | `HostelSwap.apk` (≈55 MB) | [**Download v1.0.0**](https://github.com/Shreeyanshjanu/HostelSwap/releases/download/v1.0.0/HostelSwap.apk) · [All releases](https://github.com/Shreeyanshjanu/HostelSwap/releases) |

<details>
<summary><b>📲 How to install the APK (click to expand)</b></summary>

1. Open the download link on your Android phone.
2. Tap the downloaded `HostelSwap.apk`.
3. If Android asks, allow **Install unknown apps** for your browser.
4. Open HostelSwap, sign up with your email, and verify it.
5. Set up your profile (registration number, current hostel), then post your first swap request.

The backend runs on Render's free plan, so the first request after an idle period can take about 50 seconds.
</details>

---

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

<img src="https://img.icons8.com/fluency/48/synchronize.png" width="32"/> **Reciprocal matching**<br/>
You only see students who have the room you want and want the room you have.

<img src="https://img.icons8.com/fluency/48/handshake.png" width="32"/> **Mutual confirmation**<br/>
Interest alone never creates a match. Both students have to confirm.

<img src="https://img.icons8.com/fluency/48/hourglass.png" width="32"/> **5-day expiry and 5-request limit**<br/>
Enforced by the server, using Firestore transactions.

</td>
<td width="50%" valign="top">

<img src="https://img.icons8.com/fluency/48/verified-account.png" width="32"/> **Verified accounts**<br/>
You need a verified email before you can post.

<img src="https://img.icons8.com/fluency/48/lock-2.png" width="32"/> **Privacy first**<br/>
Students who aren't part of your swap never see your personal details.

<img src="https://img.icons8.com/fluency/48/chatbot.png" width="32"/> **Cited policy assistant**<br/>
Answers come only from official LPU documents and include numbered citations.

</td>
</tr>
</table>

---

## 🏗️ Architecture

```mermaid
flowchart LR
  subgraph Phone["📱 Android phone"]
    A[Flutter app<br/>Riverpod state]
  end
  subgraph Cloud["☁️ Render"]
    B[⚡ FastAPI<br/>rules · matching · expiry job]
    I[(📚 Policy index<br/>635 passages · fastembed)]
  end
  F[(🔥 Firebase<br/>Auth + Firestore)]
  G[🧠 Groq<br/>gpt-oss-120b]
  A -- "ID token + REST" --> B
  A -. "sign-in · live reads" .-> F
  B -- "transactions" --> F
  B -- "vector search" --> I
  B -- "RAG prompt" --> G
  classDef app fill:#02569B,color:#fff,stroke:#02569B
  classDef api fill:#009688,color:#fff,stroke:#009688
  classDef fb fill:#FFCA28,color:#000,stroke:#FFA000
  classDef llm fill:#F55036,color:#fff,stroke:#F55036
  class A app
  class B,I api
  class F fb
  class G llm
```

## 🔄 User journey

```mermaid
journey
  title A student swapping BH-3 for BH-6
  section Get started
    Sign up and verify email: 4: Student
    Set up profile: 4: Student
  section Find a partner
    Post BH-3 to BH-6 request: 5: Student
    See reciprocal matches: 5: Student, HostelSwap
    Send interest: 4: Student
  section Agree
    Partner accepts: 5: Partner
    Both confirm: 5: Student, Partner
    Chat and plan office visit: 5: Student, Partner
  section Finish
    Hostel office approves: 3: LPU Office
```

<details>
<summary><b>🔁 Request lifecycle (state diagram)</b></summary>

```mermaid
stateDiagram-v2
  [*] --> Active: post request
  Active --> Expired: after 5 days
  Active --> Cancelled: owner cancels
  Active --> InterestSent: other student sends interest
  InterestSent --> Active: declined or withdrawn
  InterestSent --> PendingConfirm: accepted
  PendingConfirm --> Matched: both confirm
  Matched --> Completed: hostel office approves
  Matched --> Cancelled: either cancels
  Completed --> [*]
```
</details>

<details>
<summary><b>📨 Matching sequence (API calls)</b></summary>

```mermaid
sequenceDiagram
  autonumber
  participant A as 👤 Student A (BH-3 → BH-6)
  participant S as ⚡ HostelSwap API
  participant DB as 🔥 Firestore
  participant B as 👤 Student B (BH-6 → BH-3)
  A->>S: POST /v1/requests
  S->>DB: transaction (limit ≤ 5, expires in 5 days)
  B->>S: GET /v1/requests/{id}/matches
  S-->>B: reciprocal requests only
  B->>S: POST interest
  S-->>A: notification (no contact details)
  A->>S: accept and confirm
  B->>S: confirm
  S->>DB: create match + private conversation
  S-->>A: matched ✅
  S-->>B: matched ✅
```
</details>

<details>
<summary><b>🤖 How the assistant answers</b></summary>

```mermaid
flowchart TD
  Q[❓ Student question] --> E[Embed with all-MiniLM-L6-v2]
  E --> R[Top-k search over 635 LPU passages]
  R --> C{Relevant passages found?}
  C -- No --> N[🚫 Says it doesn't know and suggests the hostel office]
  C -- Yes --> L[🧠 Groq LLM, English only, answers from passages]
  L --> A[✅ Answer with citations 1, 2 …]
  L -. LLM unavailable .-> X[📄 Shows the matching excerpts]
```
</details>

## 📊 Knowledge base

```mermaid
pie showData title Indexed passages by source (635 total)
  "Prospectus Part C" : 390
  "SDG 11 page" : 71
  "Anti-harassment" : 45
  "Refund policies" : 35
  "Intl. resident guidelines" : 35
  "Residence page" : 34
  "Residential conditions" : 13
  "Unofficial blog posts" : 12
```

Sources include the [LPU Residence page](https://www.lpu.in/student-services/residence.php), the [Conditions for availing residential facility](https://www.lpu.in/lpu-assets/download/conditions-for-availing-residential-facility.pdf), the [Prospectus Part C](https://www.lpu.in/lpu-assets/download/prospectus/guidelines-and-application-forms-part-c.pdf) and the [refund policy](https://www.lpu.in/downloads/refund-policy-general.pdf).

---

## 📁 Project structure

<details>
<summary><b>Show the folder tree</b></summary>

```
HostelSwap/
├── backend/            ⚡ FastAPI service
│   ├── app/core/       config, errors, Firebase Admin, auth and rate limits
│   ├── app/routers/    /v1 swap + assistant endpoints
│   ├── app/services/   swap rules (transactions), hostel seeding
│   ├── app/rag/        ingest, fastembed store, assistant
│   ├── rag_index/      prebuilt embeddings (635 passages)
│   └── tests/          end-to-end flow (31 checks)
├── frontend/           📱 Flutter app (16 screens)
├── firebase/           🔥 Firestore rules and indexes
├── docs/               🌐 Static website (GitHub Pages)
└── render.yaml         ☁️ Render Blueprint
```
</details>

## 🚀 Run locally

<details>
<summary><b>⚡ Backend</b></summary>

```bash
cd backend
pip install -r requirements.txt
cp .env.example .env    # add GROK_API_KEY (a Groq key)
# save the Firebase service-account JSON as backend/firebase-credentials.json
uvicorn app.main:app --reload
```
</details>

<details>
<summary><b>📱 Flutter app</b></summary>

```bash
cd frontend
echo {"API_BASE_URL":"https://hostelswap-api.onrender.com","FIRESTORE_DATABASE_ID":"default"} > env.json
flutter run --dart-define-from-file=env.json
flutter build apk --release --dart-define-from-file=env.json
```
</details>

## ☁️ Deploy your own backend

[![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/Shreeyanshjanu/HostelSwap)

Set two secrets when Render asks for them: `GROK_API_KEY` and `FIREBASE_CREDENTIALS_JSON (the whole service-account JSON)`. Never commit either one.

## 🧪 Testing

| Check | Result |
|---|:---:|
| End-to-end API flow (matching, limit, expiry, mutual confirm, chat) | ✅ 31/31 |
| Privacy: reading another student's profile is blocked | ✅ 403 |
| Firestore rules: client writes blocked | ✅ |
| Manual test on a moto g85 5G | ✅ |

## ⚠️ Known limitations

- On Render's free plan the server sleeps when idle, so the first request can take about 50 seconds
- One LPU PDF is a scan with no text layer, so it isn't indexed
- Notifications are shown in the app only (no push notifications yet)

<div align="center">
<sub>Built with Flutter, FastAPI and Firebase for LPU students · <a href="https://shreeyanshjanu.github.io/HostelSwap/">Website</a> · <a href="https://github.com/Shreeyanshjanu/HostelSwap/releases">Releases</a></sub>
</div>
