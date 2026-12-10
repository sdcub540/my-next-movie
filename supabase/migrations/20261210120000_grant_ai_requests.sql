-- New Supabase projects give no table rights to signed-in users by default.
-- record_ai_request runs with the caller's rights, so it needs these.
-- RLS policies still limit every user to their own rows.
grant select, insert on table public.ai_requests to authenticated;
