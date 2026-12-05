# Tariff, bill and forecast

## 1. The household tariff

Egyptian household electricity is priced by **class**, and the class is decided by the month's total. Inside a class the kWh are priced in blocks, starting again from zero. Crossing into a higher class reprices every kWh of the month. That is what makes 650 and 1,000 kWh expensive boundaries.

Rates as published on EgyptERA's April 2026 page (read on 4 December 2026), in piastres per kWh, and the monthly service charge by the band the total falls in:

| Class (month's total) | Block | Rate (pt/kWh) | Service charge if the total is in this band (EGP) |
|---|---|---|---|
| 0-100 kWh | 0-50 | 68 | 1 |
| | 51-100 | 78 | 2 |
| 101-650 kWh | 0-200 | 95 | 6 |
| | 201-350 | 155 | 11 |
| | 351-650 | 195 | 15 |
| 651-1,000 kWh | every kWh | 210 | 25 |
| Over 1,000 kWh | every kWh | 258 | 40 |

These rows live in `tariff_brackets` (seed file `supabase/seed/tariff_brackets_egyptera_april2026.sql`). Two open points:
- The seed's `effective_from` is 1 August 2024, a date taken from the service-charge note on the page rather than from the rates. Check the date against EgyptERA before the bill is demonstrated.
- News reports mention a rise of about 12% from July 2026 consumption. EgyptERA's page does not show it, so it is not seeded. When it is published, the admin adds it as new rows (section 4).

## 2. The bill

`price_kwh_egp(kwh)` prices any total:
1. The class comes from the whole kWh of the total (`floor(kwh)`).
2. Every block of that class is charged from zero up to the total.
3. The service charge comes from the band that holds the total.

`calculate_home_cycle_bill_egp(home)` adds up `hourly_summaries` from the start of the home's billing cycle (its own start day, Cairo time), adds `opening_kwh` in the cycle when the home was set up, and prices the result. The tips and the projection call the same function, so they can never disagree with the bill.

### Worked values (these are also the SQL test cases)

| Month's total (kWh) | Working | Bill (EGP) |
|---|---|---|
| 0 | service 1 | 1.00 |
| 50 | 50 x 0.68 + 1 | 35.00 |
| 51 | 34.00 + 1 x 0.78 + 2 | 36.78 |
| 100 | 34.00 + 50 x 0.78 + 2 | 75.00 |
| 100.5 | still class 0-100: 34.00 + 50.5 x 0.78 + 2 | 75.39 |
| 101 | new class: 101 x 0.95 + 6 | 101.95 |
| 120 | 120 x 0.95 + 6 | 120.00 |
| 200 | 200 x 0.95 + 6 | 196.00 |
| 201 | 190.00 + 1 x 1.55 + 11 | 202.55 |
| 250 | 190.00 + 50 x 1.55 + 11 | 278.50 |
| 350 | 190.00 + 150 x 1.55 + 11 | 433.50 |
| 351 | 422.50 + 1 x 1.95 + 15 | 439.45 |
| 650 | 422.50 + 300 x 1.95 + 15 | 1,022.50 |
| 651 | new class: 651 x 2.10 + 25 | 1,392.10 |
| 1,000 | 1,000 x 2.10 + 25 | 2,125.00 |
| 1,001 | new class: 1,001 x 2.58 + 40 | 2,622.58 |

Going from 650 to 651 kWh adds 369.60 EGP for one kWh. Going from 1,000 to 1,001 adds 497.58 EGP. The app warns before these boundaries (tip rule 2 and the projection card).

## 3. Projection for this cycle and the next 7 days

Both are plain SQL views. No model is trained.

**`v_cycle_projection`**, one row per home:

| Column | Meaning |
|---|---|
| `kwh_so_far` | Metered kWh this cycle plus the opening kWh if it applies |
| `bill_so_far_egp` | `price_kwh_egp(kwh_so_far)` |
| `daily_avg_kwh` | Metered kWh divided by the days metered this cycle |
| `projected_kwh` | `kwh_so_far + daily_avg_kwh x days left` |
| `projected_egp` | `price_kwh_egp(projected_kwh)` |
| `next_boundary_kwh` | The next class or block boundary above `kwh_so_far` (50, 100, 200, 350, 650, 1,000) |
| `days_to_boundary` | At today's pace, how many days until it is crossed (empty if not this cycle) |

**`v_next7_forecast`**, seven rows per home: for each of the next 7 days, the average kWh of the same weekday over the last 4 weeks, using only days with at least 20 hours of data. A home with fewer than 7 days of data gets no rows, and the app shows "not enough data yet". The forecast is shown in kWh; money is shown for the whole cycle, because a single day's cost depends on where the cycle total ends.

Example: today is Tuesday, and the last four Wednesdays used 9.2, 10.1, 8.7 and 9.6 kWh, so tomorrow's forecast is 9.4 kWh.

## 4. Changing the tariff

Only admins edit the tariff, from the web dashboard. The dashboard copies the current rows into an editor; the admin changes rates or charges and sets the date the new tariff starts. Saving calls `replace_tariff(effective_from, rows)`, which in one transaction:

1. Checks the new rows: every class starts its blocks at 0, blocks do not overlap or leave gaps, the last block of each class is open-ended, and the classes cover every total from 0 upwards.
2. Closes the current rows with `effective_to` the day before.
3. Inserts the new rows.
4. Writes an `audit_log` row with the old and new rows.

Bills always use the rows in force on the day they are calculated. History is never repriced.

## 5. Monthly report

`v_monthly_report` gives the admin one row per home per Cairo calendar month: area, kWh, estimated bill for that kWh, peak power, hours of data, flag count, complaint count, tips shown and acted on, points awarded. No names, addresses or raw readings. The dashboard downloads it as CSV for any chosen month.
