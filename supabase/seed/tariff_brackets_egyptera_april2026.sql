-- HOUSEHOLD TARIFF AS PUBLISHED BY EGYPTERA (April 2026 page).
-- Source: https://egyptera.org/ar/TarrifApril2026.aspx, read on 4 December 2026.
--
-- Run this only after 001_schema.sql, 002_policies.sql and 003_app_alignment.sql,
-- to give the app something to bill against. It is not part of the migration.
--
-- Rates (piasters per kWh), as on the page:
--   up to 100 kWh a month:   0-50 at 68, 51-100 at 78
--   101 to 650 kWh:          0-200 at 95, 201-350 at 155, 351-650 at 195
--   651 to 1000 kWh:         210 for every kWh
--   over 1000 kWh:           258 for every kWh
-- The whole month is priced inside the class its total falls in.
--
-- Customer service charge (EGP per month, "from August 2024" on the page). It depends
-- on the kWh band the month's total falls in, so it sits on the slab row that holds
-- the total: 0-50 is 1, 51-100 is 2, 101-200 is 6, 201-350 is 11, 351-650 is 15,
-- 651-1000 is 25, over 1000 is 40. The page also lists 9 EGP for a meter read as zero
-- or closed; that case is not modelled.
--
-- NOT seeded: the roughly 12 percent household rise reported in the news from the
-- July 2026 consumption. EgyptERA's page does not show it, so it is not an official
-- table here. Add it as new rows with a new effective_from when EgyptERA publishes it.
-- The effective_from dates below are not read from the page and are an assumption.
-- Stamp duties are not seeded.
--
-- Worked examples with these rows:
--   120 kWh: 120 x 0.95 = 114.00, plus 6 service = 120.00 EGP.
--   250 kWh: 200 x 0.95 + 50 x 1.55 = 190.00 + 77.50 = 267.50, plus 11 service = 278.50 EGP.
--
-- The final slab of every class must have to_kwh = NULL. The bill function uses
-- FLOOR(total) to pick the class and the service band, and a non-null final boundary
-- would bill a fractional reading at the wrong rate.

INSERT INTO public.tariff_brackets
  (effective_from, effective_to, class_min_kwh, class_max_kwh, from_kwh, to_kwh, rate_pt_per_kwh, service_charge_egp)
SELECT * FROM (VALUES
  ('2024-08-01'::date, NULL::date, 0,    100,  0,    50,   68.0,  1.0),
  ('2024-08-01'::date, NULL::date, 0,    100,  50,   NULL, 78.0,  2.0),
  ('2024-08-01'::date, NULL::date, 101,  650,  0,    200,  95.0,  6.0),
  ('2024-08-01'::date, NULL::date, 101,  650,  200,  350,  155.0, 11.0),
  ('2024-08-01'::date, NULL::date, 101,  650,  350,  NULL, 195.0, 15.0),
  ('2024-08-01'::date, NULL::date, 651,  1000, 0,    NULL, 210.0, 25.0),
  ('2024-08-01'::date, NULL::date, 1001, NULL, 0,    NULL, 258.0, 40.0)
) AS v(effective_from, effective_to, class_min_kwh, class_max_kwh, from_kwh, to_kwh, rate_pt_per_kwh, service_charge_egp)
WHERE NOT EXISTS (SELECT 1 FROM public.tariff_brackets);
