BEGIN;

-- Exclusive themes claimed by super lifetime members no longer last one year: a claim stays valid as long as
-- the super membership does (the claim and the clients check membership separately). Every existing grant,
-- including one already past its year, moves to the far-future date new claims use
-- (superThemeService SUPER_THEME_PERMANENT_EXPIRES_AT). Grants bought with points are untouched. Rerunnable.
UPDATE theme_entitlements e
SET expires_at = TIMESTAMPTZ '9999-12-31 23:59:59+08', updated_at = now()
FROM theme_catalog c
WHERE c.theme_id = e.theme_id AND c.acquisition = 'SUPER_CLAIM'
  AND e.expires_at < TIMESTAMPTZ '9999-12-31 23:59:59+08';

COMMIT;
