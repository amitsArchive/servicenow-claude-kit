// sys_script_client | TABLE | onChange | field: FIELD
function onChange(control, oldValue, newValue, isLoading) {
  if (isLoading || newValue === '') { return; }
  var ga = new GlideAjax('XAjax');
  ga.addParam('sysparm_name', 'getThing');
  ga.addParam('sysparm_id', newValue);
  ga.getXMLAnswer(function (answer) {
    var r = JSON.parse(answer);
    if (r.ok) { g_form.setValue('TARGET', r.value); }
  });
}
