# @makechart/gantt

Gantt chart and timeline for makechart: one row per task, a bar from its start to its end along a time axis.
Works for project plans ( days and weeks ), roadmaps ( months ), schedules ( hours ) and history ( years, BC included ).


## Dimensions

 - `name` ( `NCO` ): task name, shown in the name column and used for filtering.
 - `start` ( `TONR` ): start date or time.
 - `end` ( `TONR`, optional ): end date or time. empty, or the same as `start`, makes a milestone ( a diamond ).
 - `category` ( `C`, optional ): colors the bars, fills the legend, and is used by `group`.
 - `progress` ( `R`, optional ): how much is done; 0 to 1, 0 to 100 or `45%`.

Dates are read as wall-clock time in UTC, so they don't shift with the viewer's time zone. Accepted:
`2026-03-05`, `2026/03/05`, `2026-03`, `2026`, `2026-03-05 09:30`, ISO datetime with `Z` or `+08:00`,
`2026年3月5日`, spreadsheet date serials, epoch ms, and negative years for BC.


## Config

 - `time`: whether the end date counts as part of the task ( `inclusiveEnd`, default on ), first day of the week, date format.
 - `axis`: position ( top / bottom ), the second row of larger units ( `context` ), tick label format and font.
 - `grid`: vertical lines at the ticks.
 - `sort`: none / start / end / name / duration, asc or desc.
 - `row`: name column on / off and max width, row spacing, max row height, stripes, font.
 - `group`: group tasks by category under title rows, with a summary bar.
 - `bar`: fill or outline, color ( auto = by category ), corner radius, opacity.
 - `progress`: fill ( done part solid, rest lighter ) or overlay ( a thin bar inside ).
 - `milestone`: diamond size and color.
 - `label`: content ( auto / name / duration / dates / progress ), position ( auto / inside / outside ), color, font.
 - `today`: a line at today or a given date, with a tag.
 - `weekend`: shade weekends when the ticks are days or hours.

Date formats use `YYYY YY MMMM MMM MM M DD D ddd HH H mm ss Q`; text in `[ ]` is kept as is.


## Styles

`default`, `timeline` ( names on the bars, pill bars, axis below ), `grouped`, `classic` ( square bars, stripes,
weekends, dates ), `outline`, `minimal`.


## Samples

`project` ( project plan with phases, progress and milestones ), `history` ( Chinese dynasties ), `schedule`
( a two-day conference ). Each in en and zh-TW.
