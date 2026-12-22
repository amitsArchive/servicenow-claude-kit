// sys_script_include | client callable | name: XAjax
var XAjax = Class.create();
XAjax.prototype = Object.extendsObject(AbstractAjaxProcessor, {
  getThing: function () {
    var id = this.getParameter('sysparm_id');
    var out = { ok: false };
    var gr = new GlideRecordSecure('TABLE');
    if (gr.get(id)) { out.ok = true; out.value = gr.getValue('FIELD'); }
    return JSON.stringify(out);
  },
  type: 'XAjax'
});
