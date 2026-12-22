(function () {
  var DRY_RUN = true;            // flip only after the dry-run count matches
  var SLUG = 'SLUG';             // message prefix: gs.info reaches syslog, so `sn logs` can find these lines
  var TABLE = 'TABLE';
  var QUERY = 'ENCODED_QUERY';
  var LIMIT = 200;               // expected count + margin
  var BATCH = false;             // true = process LIMIT rows per run even when more match; repeat until count is 0
  var RUN_RULES = false;         // true = business rules, flows and notifications fire

  // Name the update set before writing: a change caught by the wrong set, or by a
  // Default set, is the failure that is hardest to spot afterwards.
  function updateSetLine() {
    var id = '';
    try {
      id = '' + new GlideUpdateSet().get();   // global API, fenced in some scoped contexts
    } catch (e) {
      id = '';
    }
    if (!id) {
      var pref = new GlideRecord('sys_user_preference');
      pref.addQuery('name', 'sys_update_set');
      pref.addQuery('user', gs.getUserID());
      pref.orderByDesc('sys_updated_on');
      pref.setLimit(1);
      pref.query();
      if (pref.next()) { id = pref.getValue('value'); }
    }
    if (!id) { return 'UNKNOWN - could not read the current update set'; }
    var us = new GlideRecord('sys_update_set');
    if (!us.get(id)) { return 'UNKNOWN - ' + id + ' not found'; }
    var line = us.getValue('name') + ' [scope ' + us.getDisplayValue('application') +
      ', state ' + us.getValue('state') + ']';
    if (us.getValue('is_default') === 'true') { line += '  !! Default set - NOT captured'; }
    if (us.getValue('state') !== 'in progress') { line += '  !! not in progress'; }
    return line;
  }
  gs.info('[' + SLUG + '] update set: ' + updateSetLine());

  var gr = new GlideRecord(TABLE);
  if (!gr.isValidEncodedQuery(QUERY)) { gs.error('[' + SLUG + '] invalid query, aborting'); return; }

  // Real total, not capped by LIMIT: if more rows match now than at the dry run, stop.
  var agg = new GlideAggregate(TABLE);
  agg.addEncodedQuery(QUERY);
  agg.addAggregate('COUNT');
  agg.query();
  var total = agg.next() ? parseInt(agg.getAggregate('COUNT'), 10) : 0;
  var head = 'matched=' + total + ' limit=' + LIMIT + ' batch=' + BATCH + ' dry_run=' + DRY_RUN;
  gs.info('[' + SLUG + '] ' + head);   // gs.print is fenced off in a scoped app; read the run with `sn logs`
  if (total > LIMIT && !BATCH) { gs.error('[' + SLUG + '] matched > LIMIT, aborting: re-check the query, or set BATCH = true'); return; }

  gr.addEncodedQuery(QUERY);
  gr.setLimit(LIMIT);
  gr.query();

  var ids = [];
  while (gr.next()) {
    gr.setValue('FIELD', 'VALUE');
    if (!DRY_RUN) {
      gr.setWorkflow(RUN_RULES);
      gr.autoSysFields(false);   // keep sys_updated_on/by; remove if the audit trail should show the fix
      gr.update();
    }
    ids.push(gr.getUniqueValue());
  }
  gs.info('[' + SLUG + '] ' + (DRY_RUN ? 'would update ' : 'updated ') + ids.length);
  gs.info('[' + SLUG + '] ids=' + ids.join(','));
})();
