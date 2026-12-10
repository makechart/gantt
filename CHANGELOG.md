# Change Logs

## v0.0.2

 - date format ( ticks, context row, milestone and tooltip text ) follows the i18n module's language first,
   then `<html lang>`, same as `@plotdb/chart`. Before, it only read `<html lang>`, so a zh-TW page
   with an English `<html lang>` showed Chinese samples on an English time axis.


## v0.0.1

init release

 - gantt chart / timeline on the lite base ( `@makechart/base` `lite/index.html`, no d3 )
 - dimensions: `name`, `start`, `end` ( optional ), `category` ( optional ), `progress` ( optional )
 - dates are read in UTC: `YYYY-MM-DD`, `YYYY/MM/DD`, `YYYY-MM`, `YYYY`, ISO datetime ( with or without time zone ),
   `2026年3月5日`, spreadsheet date serials, epoch ms, and negative years ( BC )
 - a task without an end ( or with the same start and end ) is a milestone, drawn as a diamond
 - progress accepts 0 to 1, 0 to 100, or `45%`
 - time axis picks hours, days, weeks, months, quarters, halves or years from the span and width,
   with a second row of larger units ( `axis.context` ) and a custom format ( `axis.format` )
 - name column with ellipsis, sorting, grouping by category with title rows and summary bars
 - bar styles ( fill / outline, radius, color by category or single ), progress ( fill / overlay ),
   labels ( auto / name / duration / dates / progress, inside or outside ), today line, weekend shading
 - tooltip, category legend, transitions, and clicking a bar filters by `name` ( `interactions`: `click` )
 - `samples`: project plan, Chinese dynasties, conference schedule ( en / zh-TW )
 - `styles`: `default`, `timeline`, `grouped`, `classic`, `outline`, `minimal`
 - `tabinfo` and zh-TW i18n
 - test cases ( `test/index.ls`, run with `npm test` via `@makechart/viewer` )
