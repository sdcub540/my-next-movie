-- New Supabase projects give no table rights to signed-in users by default.
-- RLS policies still limit every user to their own rows.
-- The app reads, adds (upsert that ignores duplicates) and removes rows.
grant select, insert, delete on table public.saved_movies to authenticated;
