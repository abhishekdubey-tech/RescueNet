# RescueNet

**When Every Second Matters.** A mobile responsive emergency coordination MVP for a university hackathon demonstration. RescueNet supplements official emergency services and does not dispatch ambulances, police, fire services, or send SMS/push notifications. In India, call **112** for immediate emergency assistance.

## What works now

- Separate React Router pages for landing, login/register, about, citizen dashboard, emergency request, request list/tracking, resources, profile, responder views, and admin views.
- Local demo authentication and role-based navigation with persistent browser sessions. Demo role selection is intentionally not production security.
- SOS request submission with category, description, contact, manual address, optional browser GPS consent, confirmation, unique local ID, duplicate-submit guard, and local persistent status.
- Citizen request tracking and cancellation while pending; local responder accept flow (demo verification toggle); live demo counts in admin view.
- Nearby OpenStreetMap facilities queried from Overpass after location consent, with search, category filter, and directions. Data can be incomplete; no capacity claims.
- Animated route transitions, responsive drawer, emergency call guidance, and reduced-motion CSS.
- Supabase PostgreSQL schema and RLS starter migration.

## Ready-to-use demo accounts

On the **Log in** page, choose one of the Quick Demo Access cards. No password is needed in local demo mode:

- Citizen: `citizen.demo@rescuenet.test`
- Responder: `responder.demo@rescuenet.test`
- Administrator: `admin.demo@rescuenet.test`

These are simulated local browser sessions, not Supabase users. The three roles share local demo request storage in the same browser. The responder demo starts unverified; turn on its clearly marked demo verification switch to demonstrate request acceptance and status progression.

## Demo workflow

1. Run the app and register with any email and a password of at least six characters. This creates a browser-local demo session.
2. Submit a request at **Emergency SOS**. Enter the minimum description and contact; address and GPS are optional. Confirm the request.
3. Open a second browser profile (or sign out and sign in as a Responder demo account) to view incoming requests. The demo responder must toggle the demo verification control to accept.
4. Sign back in as the original citizen and open **My requests** to see the accepted status. State is shared only between tabs in the same browser origin/storage; different browsers/devices do not sync.
5. Admin demo counts reflect requests in that browser's local storage.

## Run locally

Requires Node.js 20.19+ or 22.12+ and npm.

```bash
npm install
npm run dev
```

Open the local URL printed by Vite. Create `.env.local` from `.env.example` for future integrations. Current app runtime uses local demo storage; setting Supabase variables alone does not switch the application to Supabase.

## Supabase setup (database foundation)

1. Create a Supabase project.
2. Apply `supabase/migrations/202612300001_rescuenet.sql` through the SQL editor or Supabase CLI after linking the project.
3. Configure Supabase Auth email/password and a server-side profile creation trigger before using accounts.
4. Keep only the project URL and anon/publishable key in frontend configuration. Never put a `service_role` key in browser code.
5. Review policies with real test users before launch. The migration intentionally does not grant unassigned responders access to pending request rows, because standard row policies cannot redact only the precise location/contact columns. Add a reviewed server-side summary RPC for incoming requests, then expose details only after atomic assignment.

The current client does not yet call Supabase Auth, queries, or Realtime. The SQL migration is a secure starting point, not a claim that the deployed backend is connected. The `accept_emergency_request` RPC is designed to atomically claim a request for a verified, available responder.

## Integrations and configuration

- **Supabase:** `.env.example` includes `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`; account/data/realtime integration still needs implementation.
- **Gemini:** `.env.example` includes server-only `GEMINI_API_KEY`. No Gemini endpoint is included yet; no AI claims are made by the running demo.
- **Maps/resources:** resource lookup uses user-consented browser coordinates and the public OpenStreetMap Overpass endpoint. Leaflet map tiles and a production geocoding service are not configured. Resource freshness and availability are not guaranteed.
- **Push/SMS:** not configured. No delivery is claimed.

## Build and deploy

```bash
npm run build
npm run preview
```

Deploy the generated `dist/` directory to Vercel (Vite preset). Add a rewrite so all application paths serve `/index.html` (for example a `vercel.json` rewrite from `/(.*)` to `/`). Add environment variables only after implementing the corresponding backend integrations. Apply and review Supabase migrations separately. Do not deploy this local-demo authentication as production authentication.

## Known MVP limitations

- Demo accounts and requests are stored in browser local storage; there is no cross-device sync, real login, database writes, Realtime, or true responder/admin authorization.
- Admin and responder dashboards are demonstration flows. Admin user/responder management, approval persistence, and status progression beyond acceptance are not implemented.
- Password reset is explained as unavailable in demo mode.
- AI assistance, push notifications, and live route/map presentation are not implemented. Resource records depend on external OpenStreetMap community data.
- Verify all backend security policies and operational procedures before any real emergency use.

