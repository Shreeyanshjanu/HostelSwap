<div align="center">

# 🏠 HostelSwap

**Find a verified student who wants your hostel room, and swap only when both of you agree.**

[![Website](https://img.shields.io/badge/Website-live-1f6f54?style=for-the-badge&logo=githubpages&logoColor=white)](https://shreeyanshjanu.github.io/HostelSwap/)
[![Download APK](https://img.shields.io/badge/Android-Download%20APK-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/Shreeyanshjanu/HostelSwap/releases/latest)
[![API](https://img.shields.io/badge/API-Render-46E3B7?style=for-the-badge&logo=render&logoColor=black)](https://hostelswap-api.onrender.com/health)

![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-Auth%20%2B%20Firestore-FFCA28?logo=firebase&logoColor=black)
![Groq](https://img.shields.io/badge/LLM-Groq%20gpt--oss--120b-F55036)
![Tests](https://img.shields.io/badge/e2e%20checks-31%2F31%20passing-brightgreen)

🌐 **Website:** https://shreeyanshjanu.github.io/HostelSwap/ (interactive walkthrough of the swap flow)

</div>

> ⚠️ **Disclaimer:** HostelSwap is a student project. It is **not** run by LPU, and it does **not** approve or carry out hostel allotment changes. Every swap has to be approved by the LPU Residential Services office.

---

## ✨ Features

| | Feature | How it works |
|---|---|---|
| 🔁 | **Reciprocal matching** | You only see students who have the hostel you want and want the one you have |
| 🤝 | **Mutual confirmation** | Interest alone never creates a match. Both students have to confirm |
| ⏳ | **5-day expiry** | Requests close automatically (a server job runs every 15 minutes) |
| 🔢 | **Up to 5 active requests** | Checked inside a Firestore transaction |
| ✅ | **Verified accounts** | You need a verified email before you can post |
| 🔒 | **Privacy** | Students who aren't part of your swap never see your personal details. Client writes are blocked by Firestore rules |
| 💬 | **Private chat** | Opens only after both students confirm |
| 🤖 | **Cited policy assistant** | Answers come only from official LPU documents, always in English. If the documents don't cover a question, it says so |

## 🏗️ Architecture

```mermaid
flowchart LR
  A[📱 Flutter app<br/>Riverpod] -- Firebase ID token --> B[⚡ FastAPI<br/>Render]
  A -. sign-in and live reads .-> F[(🔥 Firebase<br/>Auth + Firestore)]
  B -- transactions --> F
  B -- RAG prompt --> G[🧠 Groq LLM]
  B -- vector search --> I[(📚 Policy index<br/>635 passages)]
```

## 🔄 Swap lifecycle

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
```

```mermaid
sequenceDiagram
  participant A as Student A (BH-3 → BH-6)
  participant S as HostelSwap API
  participant B as Student B (BH-6 → BH-3)
  A->>S: POST /v1/requests
  B->>S: GET /v1/requests/{id}/matches
  B->>S: POST interest
  S-->>A: notification (no contact info)
  A->>S: accept + confirm
  B->>S: confirm
  S-->>A: match + private chat
  S-->>B: match + private chat
```

## 📊 Knowledge base

```mermaid
pie title Indexed passages by source (635 total)
  "Prospectus Part C" : 390
  "SDG 11 page" : 71
  "Anti-harassment" : 45
  "Intl. resident guidelines" : 35
  "Residence page" : 34
  "Refund policies" : 35
  "Residential conditions" : 13
  "Unofficial blog posts" : 12
```

Sources include the [LPU Residence page](https://www.lpu.in/student-services/residence.php), the [Conditions for availing residential facility](https://www.lpu.in/lpu-assets/download/conditions-for-availing-residential-facility.pdf), the [Prospectus Part C](https://www.lpu.in/lpu-assets/download/prospectus/guidelines-and-application-forms-part-c.pdf) and the [refund policy](https://www.lpu.in/downloads/refund-policy-general.pdf). Embeddings use `all-MiniLM-L6-v2` through ONNX/fastembed, with no PyTorch, so the backend fits in Render's 512 MB free tier.

## 📁 Project structure

```
backend/      FastAPI app (core, routers, services, rag, llm), tests, rag_index/
frontend/     Flutter Android app (16 screens)
firebase/     Firestore rules and indexes
docs/         Static website (GitHub Pages)
render.yaml   Render Blueprint
```

## 🚀 Run locally

```bash
# Backend
cd backend
pip install -r requirements.txt
cp .env.example .env          # add GROK_API_KEY (Groq key)
# place the Firebase service-account JSON at backend/firebase-credentials.json
uvicorn app.main:app --reload

# App
cd frontend
echo {"API_BASE_URL":"http://127.0.0.1:8000","FIRESTORE_DATABASE_ID":"default"} > env.json
flutter run --dart-define-from-file=env.json
```

## ☁️ Deploy the backend to Render

[![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/Shreeyanshjanu/HostelSwap)

When prompted, set two secrets: `GROK_API_KEY` and `FIREBASE_CREDENTIALS_JSON` (paste the full service-account JSON). Never commit either one.

## 🧪 Testing

- `python backend/tests/e2e_flow.py`: 31/31 checks covering matching, the request cap, expiry, mutual confirmation, privacy (403 on another student's profile) and chat
- Manual testing was done on a physical moto g85 5G

## ⚠️ Known limitations

- On Render's free tier the server sleeps when idle, so the first request can take about 50 seconds
- One LPU PDF is a scan with no text layer, so it isn't indexed
- Push notifications are shown in the app only (no FCM yet)
