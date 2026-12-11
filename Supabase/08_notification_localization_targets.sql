-- 08_notification_localization_targets.sql
--
-- Two changes to get_notification_targets, both needed by the localized push
-- notifications added in 07:
--
-- 1. Return each device's app_version. Notification text is now localized on
--    the device via APNs loc-key, which only works on builds whose bundle
--    carries the notif.* strings. The Edge Function uses this column to send
--    older installs the old pre-translated English instead of a key they
--    cannot resolve.
--
-- 2. Add ORDER BY. send-match-notification pages through this result with
--    .range() to get past PostgREST's max_rows cap, and its comment already
--    assumed an ordering that was never actually here. Without one, Postgres
--    may return rows in a different order per page, so some devices get
--    notified twice and others not at all.
--
-- The return type changes, which CREATE OR REPLACE cannot do, so the function
-- is dropped first. Safe to re-run.

drop function if exists get_notification_targets(TEXT, TEXT);

CREATE FUNCTION get_notification_targets(
    p_tournament_name TEXT,
    p_round_name TEXT
)
RETURNS TABLE(token TEXT, app_version TEXT) AS $$
DECLARE
    v_is_main BOOLEAN;
    v_is_final BOOLEAN;
BEGIN
    v_is_main := is_main_tournament(p_tournament_name);
    v_is_final := is_final_round(p_round_name);

    RETURN QUERY
    SELECT dt.token, dt.app_version FROM device_tokens dt
    WHERE dt.notification_setting != 'none'
      AND (
          -- all_results: everyone gets all notifications
          dt.notification_setting = 'all_results'
          OR
          -- main_events: only main tournament notifications
          (dt.notification_setting = 'main_events' AND v_is_main)
          OR
          -- finals_only: only finals of main tournaments
          (dt.notification_setting = 'finals_only' AND v_is_main AND v_is_final)
      )
    ORDER BY dt.token;
END;
$$ LANGUAGE plpgsql;
