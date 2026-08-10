-- 055_follow_policies.sql
-- Row Level Security policies for follows table

ALTER TABLE public.follows ENABLE ROW LEVEL SECURITY;

-- Allow any authenticated user to read follow relationships (lists). If you want to hide follows, adjust the USING clause.
CREATE POLICY "allow_select_follows" ON public.follows
  FOR SELECT
  USING (auth.role() IS NOT NULL);

-- Allow inserting a follow only if the authenticated user is the follower and not following themselves
CREATE POLICY "allow_insert_follow" ON public.follows
  FOR INSERT
  WITH CHECK (auth.uid() = follower_id AND follower_id <> following_id);

-- Allow deleting a follow only if the authenticated user is the follower
CREATE POLICY "allow_delete_follow" ON public.follows
  FOR DELETE
  USING (auth.uid() = follower_id);

-- Disallow updates (no update policy). If update needed, add explicit policy.
