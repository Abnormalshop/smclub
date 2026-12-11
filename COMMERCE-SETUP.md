# ABNORMAL commerce development

The live GitHub Pages preview is a browser-local sandbox. It deliberately does not accept passwords, authenticate a real user, create real orders, charge money or send shipments. Prices, variants, stock, rewards and the sample member are fictional. The public admin preview controls only the current browser's sample state. Never enter real addresses, customer data or credentials.

## First real administrator
1. Create a separate Supabase development project. Enable confirmed email authentication.
2. Run supabase/migrations/001_store.sql in its SQL editor; test policies before enabling live services.
3. In Authentication > Users create/invite the owner using their intended email. Use a unique strong password or invitation link; no credentials belong in GitHub.
4. Copy the actual verified auth user's UUID, then as project owner execute: INSERT INTO public.store_admins(user_id) VALUES ('<verified-user-uuid>');
5. Configure approved site URL and redirect URLs; use only the publishable client key in the browser. Never expose service-role keys or OAuth secrets.

## Remaining production integration
Connect frontend auth and session handling, profiles, favorites, carts, reviews and admin screens to Supabase with the user's JWT. Test anonymous, member A, member B, and admin RLS. Build server-side checkout, stock reservations, coupon validation, verified payment webhooks, refunds, fulfillment and points ledger. Establish account deletion/retention, actual prices and product variants, shipping, privacy and legal policies. Move commercial deployment off GitHub Pages before real transactions. Google/LINE OAuth and actual payment are intentionally not enabled.

Database schema is an initial migration, not a deployed or audited production backend. No real data was seeded. The six products are inactive until verified commercial data is entered. 
