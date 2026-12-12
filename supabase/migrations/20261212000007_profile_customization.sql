-- Add customizable profile fields: display_name, bio, and preset avatar_id.
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS display_name text
    CONSTRAINT profiles_display_name_length CHECK (display_name IS NULL OR char_length(display_name) <= 50),
  ADD COLUMN IF NOT EXISTS bio text
    CONSTRAINT profiles_bio_length CHECK (bio IS NULL OR char_length(bio) <= 160),
  ADD COLUMN IF NOT EXISTS avatar_id text NOT NULL DEFAULT 'pigeon_amber'
    CONSTRAINT profiles_avatar_id_length CHECK (char_length(avatar_id) BETWEEN 1 AND 40);
