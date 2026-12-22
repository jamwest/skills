# Change checklist

One list, read by two skills at two times:

- **`/change-plan`** answers each item per subtask, before code exists: one line, or "doesn't
  apply". An item it can't answer becomes a product call (questions file) or a task in a subtask.
  A removal still answers (a), (e) and (l) one by one. "Removal, so (b) to (k) don't apply" is not
  an answer: the people who lose the removed behaviour are part of the change.
- **`/review`**'s Behaviour axis checks the code against each item, and against the plan's answer
  when there is one.

Each item has a **Plan** line (the question to answer before code) and a **Review** line (what to
check in the diff). Review findings cite file:line and give a concrete scenario ("two submits from
one account: …").

When a review finding traces to an item here that the plan answered wrongly or skipped, the fix is
usually a sharper Plan line in this file. When it traces to nothing here, it may need a new item.

## (a) Paths

- **Plan:** list every entry point the subtask adds or changes, and every sibling path that does
  the same kind of thing: every sender, every close, cancel or withdraw path, every scheduler or
  cadence that acts on the same data. Does each sibling get the change, or why not? For an action
  the subtask guards (a disabled button, a hidden control), list every way a user can trigger it:
  the button, Enter in a form field, a keyboard shortcut, a URL. Is each one guarded?
  For each link a new screen shows, which flag and permission guard the page it opens? Does the new
  screen's own guard cover them, or does the link change when they are off?
- **Review:** for each entry point the diff adds or changes (server function, route handler,
  exported function), list its outcome branches (e.g. created, linked, restored, refused). Flag any
  branch that skips a step its sibling branches do: saving an answer, crediting, writing the
  session, recording an audit. For each guard the diff adds to a control (disabled, hidden), try
  the other triggers: press Enter in a field of the same form, submit the form directly. Flag an
  action the guard was meant to stop that still runs. For each link the diff adds, read the target
  route's guard. Flag a link shown to someone the target refuses or 404s.

## (b) Repeats and partial failure

- **Plan:** for each sequence of writes or external calls, what happens if the same request runs
  twice at once, or fails between steps? Which writes share a transaction?
- **Review:** for each sequence of writes or external calls, ask the same. Flag any state left
  half-written, duplicated or orphaned, and any two writes in separate transactions that must
  succeed or fail together.

## (c) Failure the user sees

- **Plan:** for each new failure, what does the user see, and can they do anything about it?
  The person who deploys and configures the app is a user too. For each new setting, what do they
  see when the value is wrong?
  For each query the subtask adds to an existing page, what does the page show while it loads and
  when it fails? Only the part that needs the data waits or shows the error.
- **Review:** for each failure return or caught error, trace it to what the user is shown. Flag a
  message that blames the wrong thing, a failure swallowed with nothing shown, and a retry that
  cannot succeed. For each new env key or setting, try bad values: empty, missing the scheme
  (`example.com` for a URL), only the scheme (`https://`), the wrong type. Flag a value that
  crashes startup with an error that does not name the key, or hides the other errors in the same
  check. For each query the diff adds to a page that already showed content, make it fail. Flag a
  loading or error state that replaces content the page showed before, such as a failed second
  call that hides the whole list and its links.

## (d) States the change reads

- **Plan:** for each stored state or enum value the subtask shows, counts or branches on, which
  code writes it (including other apps)? Does a writer really leave it in place in the situation
  the screen says it stands for?
  For each column the subtask writes a new kind of value into (a value that is unverified, typed by
  someone else, or made by a new path), grep every reader of that column across all apps and
  packages. Say what each reader does with the new value: show it, text it, match on it, or
  suppress something by it.
- **Review:** for each stored state or enum value the diff displays, counts or branches on, find
  every place that writes it, including code outside the diff and in other apps (grep the column or
  value). For the situation the UI or docs say the value stands for, confirm a writer actually
  leaves it in place, including after a rollback or a failure part-way. Flag a value that no path
  can produce in that situation, citing the writer's file:line.

## (e) Who can reach it

- **Plan:** for each new or moved write, which identities can reach it before and after? Is any
  identity new? For each read that starts returning a new field (a count, a name, a date), which
  permissions can call that read? A read shared by two permissions gives the new field to both,
  even when only one screen shows it.
- **Review:** for each write the diff adds, or moves to a different auth guard or helper, read that
  guard's body even when the diff doesn't touch it. List which identities could reach the write
  before the change and which can after. Flag any identity that is new. Then ask:
  - Can the identity change between the page loading and the write? Cookies and local storage are
    shared by every tab, so another tab can sign in or start a session.
  - Does an optional auth or ownership parameter skip its check when it is left out? A check that
    passes when the parameter is missing fails open.

  Flag a write that stores data against a different user than the one who loaded the page.

  For each read whose result gains a field, read its permission check and list every permission
  that passes it. Flag a new field returned to a permission whose screens never show it, such as a
  staff name or a tenant-wide count reaching a caller who only needed the read for another page.

## (f) Pages open across a deploy

- **Plan:** does any server function, endpoint or message keep its name but change its input or
  result shape? What does a page built before the deploy do with it?
- **Review:** for each server function, endpoint or message whose input or result shape the diff
  changes but whose name or id stays the same, ask: what happens to a page or client built before
  the deploy? Flag a client that would crash on the new result shape. Also flag an input field
  whose meaning changes, because an old server drops fields it does not know and still reports
  success.

## (g) Widened sets

- **Plan:** does the subtask extend a rule from one member to a set (every form, role, tenant)?
  List the members. When the ticket names a kind of record (tests, reviews, questionnaires,
  active patients), find the rule the code already uses to pick that set: grep the shared types
  for a predicate or enum. Use it, or say why not. Don't copy the ticket's wording into a new
  filter.
- **Review:** when the diff extends a rule from one member to a whole set, check every member of
  the set, not just the one the tests use. Also check that a member outside the set is still
  refused. For each filter the diff adds, search for an existing predicate or enum for the same
  set. Flag a filter that repeats it or picks a different set.

## (h) Go back and change

- **Plan:** does an answer show or hide another field, card or control? What happens to the hidden
  one's saved value?
- **Review:** for each field, card or control that a different answer shows or hides, walk through
  this: answer it, go back, change the answer that controls it so it is hidden, then come forward
  again. Flag any saved value or setting from the hidden control that still has an effect: it
  disables something, gets submitted, or fails validation.

## (i) Keys and conflicts

- **Plan:** for each migration and each insert or upsert, which unique keys apply after the
  migration, and can the new code legitimately write two rows that share one?
- **Review:** for each migration and each insert or upsert the diff adds or changes, list the
  unique keys on that table after the migration, and what each conflict clause targets ('on
  conflict do nothing' with no target matches every unique key). Then try rows the new code
  legitimately writes twice under a kept old key: two items sharing a date or offset, a value
  edited onto another's, a new version or run returning to an earlier one's value. Flag any second
  row a kept key silently drops, any conflict target with no exactly matching unique index (a
  partial index needs the same WHERE clause), and any rows older code still writes during a deploy
  that lose their protection or start failing.

## (j) Rollback

- **Plan:** if this deploys, writes data, then rolls back, what does the old code do with the new
  data (new enum values, new columns, new JSON shapes, new rows)?
- **Review:** for each new stored value or shape, find the old code that reads that table or field.
  Flag old code that would crash, drop the data, or act on it wrongly after a rollback.

## (k) Audit

- **Plan:** for each write, who is recorded as doing it (actor id and accessor type), on every
  path, including system jobs and staff acting for someone else? For each read that writes an
  audit row, list every way the read runs again without a new visit: window focus, reconnect,
  retry after an error, a remount, a polling interval. Which of them should write a row?
- **Review:** for each write the diff adds or changes, check what the audit or history row records
  as the actor. Flag a missing audit row on one path but not its siblings, and a row that records
  the wrong actor or accessor type. For an audited read, check the client query's refetch and
  retry options against the defaults. Flag any repeat the plan didn't mean to audit.

## (l) Every caller and screen

- **Plan:** list every caller of the changed function and every screen, email and SMS that shows
  the changed thing. Is each one still right (labels, wording, timing, one-time versus ongoing)?
  When the subtask removes or replaces a behaviour, name who loses it. If the replacement only runs
  behind a flag, for some tenants or for some roles, what happens to everyone outside it? When the
  subtask renames a thing, list the old name's uses across the whole repo: code, comments, docs,
  the glossary, not only the files in the subtask.
  When the subtask shows a set that another screen also shows (a clinic's questionnaires), do both
  use the same order and the same names? Get both from one shared helper.
  For each value the browser works out (today's date, "overdue", a shown name), is it still right
  when the page stays open past midnight or through sleep? Is it right with each display flag on
  and off? Search and sort must use the same value the screen shows.
  For changed copy, list every state that renders it (each branch of the component, with and
  without the record's data), and check the words are true in each. Copy that says what will
  happen ("saved", "sent", "kept") is often true in one branch only. Copy that says how the
  screen works ("when you save", "after you confirm") must match the controls that exist: no save
  button, no "when you save". Check every sentence of changed copy this way, including copy
  rewritten to fix an earlier review finding.
  For each value a screen renders from the router location (path, search, history state), what
  does the screen show while the next page is still loading? The location changes as soon as a
  navigation starts, before the next page shows.
- **Review:** grep every caller of each changed function and every place that shows the changed
  value. Flag a caller or screen that now shows the wrong thing or still follows the old rule.
  For a removal or replacement, read the replacement's gate (flag, tenant setting, role) and flag
  any user who had the old behaviour and gets neither. For a rename, grep the old name across the
  whole repo, including comments and docs in files the diff doesn't touch, and flag every use that
  now names something that no longer exists. For a set the diff shows, find every other screen
  that shows the same set. Flag a different order or different names, and a sort written twice
  instead of shared. For a date or time worked out once in the browser,
  flag a page that keeps the old value after midnight or sleep. For a search or sort on a display
  value, flag one that ignores a flag the display obeys. For changed copy, find every branch that
  renders it and flag one where the words are false. For a value rendered from the router location
  (path, search, history state), start a navigation to a slow page and flag a screen that changes
  before the next page shows.

## (m) New case, old readers

- **Plan:** does the subtask add a new case of something that already exists: a state, kind,
  role, category, actor or channel? For each one, ask what a reader that doesn't know about it
  does. Grep the readers of the existing concept (every `status = 'active'`, every
  `actor.type === …`, every filter on the category). If an unaware reader treats the new case as
  an old one, and that is wrong, choose a model where unaware readers are safe: a new status or
  enum value, not a side field next to the old one; an allowlist, not a denylist; one shared check,
  not a check in each reader. A new case is fine when every reader's default is already right.
- **Review:** for each new case the diff adds, grep the readers of the concept it extends. Count
  how many the diff patches (the same `isNull(x)` or `!x` guard added in several places is the
  sign) and how many it misses. Flag a missed reader with its file:line and what it now does wrong.
  When the right behaviour depends on every reader remembering the new guard, report the model as
  the finding: name the model where unaware readers are safe, and the guards it lets the author
  delete. Report one finding for the model, with the missed readers listed under it.
