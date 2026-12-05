# NSL Farmer Testimonials — pilot

Nuziveedu Seeds MDO video testimonial app (free hosting: GitHub Pages + Supabase).

- **MDO app:** `https://<github-username>.github.io/nsl-pilot/`
- **Marketing dashboard:** the same link with `#admin` at the end

## Files

| File | What it is |
| --- | --- |
| `index.html` | The whole app: MDO camera app and the marketing dashboard |
| `config.js` | Your Supabase Project URL and publishable key (edit this) |
| `supabase-setup.sql` | Run once in Supabase → SQL Editor to create tables, storage and access rules |
| `sw.js`, `manifest.webmanifest`, `icon-*.png` | Let MDOs add the app to the home screen and open it offline |

Free-tier limits for the pilot: Supabase gives 1 GB of file storage and a 50 MB limit per file. Recordings are capped at 2 minutes (about 23 MB a minute). A free Supabase project pauses after 7 days with no activity; open the Supabase dashboard and click Restore to wake it.
