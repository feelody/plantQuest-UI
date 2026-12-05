-- Compatibility with the first private build; no change to any other database.
DO $$ BEGIN
    IF to_regclass('public.pq_gardens') IS NOT NULL THEN
        ALTER TABLE public.pq_gardens ADD COLUMN IF NOT EXISTS photo_exclusions TEXT NOT NULL DEFAULT '';
    END IF;
END $$;
