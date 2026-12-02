/*
 * dc-lite.js — a tiny stand-in runtime so the design-canvas mockups (.dc.html)
 * open on their own in any browser. It supports exactly what the mocks use:
 * {{path}} holes, <sc-for>, <sc-if>, on* event bindings, and a DCLogic base
 * class with state / setState. It is a preview tool, not production code.
 */
(function () {
  'use strict';

  class DCLogic {
    constructor(props) { this.props = props || {}; this.state = {}; }
    setState(patch) {
      const p = typeof patch === 'function' ? patch(this.state, this.props) : patch;
      this.state = Object.assign({}, this.state, p);
      schedule();
    }
    forceUpdate() { schedule(); }
  }
  window.DCLogic = DCLogic;

  const WHOLE = /^\s*\{\{\s*([^}]+?)\s*\}\}\s*$/;
  const ANY = /\{\{\s*([^}]+?)\s*\}\}/g;
  const EVENTS = {
    onclick: 'click', onchange: 'input', oninput: 'input', onkeydown: 'keydown',
    onkeyup: 'keyup', onfocus: 'focus', onblur: 'blur', onsubmit: 'submit',
    onmouseenter: 'mouseenter', onmouseleave: 'mouseleave'
  };

  let template = [], host = null, inst = null, pending = false;

  function lookup(scope, path) {
    path = path.trim();
    if (path === 'true') return true;
    if (path === 'false') return false;
    if (/^-?\d+(\.\d+)?$/.test(path)) return Number(path);
    return path.split('.').reduce(function (o, k) { return o == null ? undefined : o[k]; }, scope);
  }
  function interp(str, scope) {
    return str.replace(ANY, function (_, p) { const v = lookup(scope, p); return v == null ? '' : String(v); });
  }
  function holeOf(attr) { const m = WHOLE.exec(attr || ''); return m ? m[1] : null; }

  function proc(node, scope) {
    if (node.nodeType === 3) {
      const t = node.textContent;
      return [document.createTextNode(t.indexOf('{{') < 0 ? t : interp(t, scope))];
    }
    if (node.nodeType !== 1) return [];
    const tag = node.tagName.toLowerCase();
    const out = [];
    if (tag === 'sc-for') {
      const list = lookup(scope, holeOf(node.getAttribute('list')) || '') || [];
      const as = node.getAttribute('as') || 'item';
      list.forEach(function (it, i) {
        const sc = Object.create(scope); sc[as] = it; sc.$index = i;
        node.childNodes.forEach(function (c) { out.push.apply(out, proc(c, sc)); });
      });
      return out;
    }
    if (tag === 'sc-if') {
      if (lookup(scope, holeOf(node.getAttribute('value')) || 'false')) {
        node.childNodes.forEach(function (c) { out.push.apply(out, proc(c, scope)); });
      }
      return out;
    }
    const el = document.createElementNS(node.namespaceURI, node.localName);
    let valueProp;
    Array.prototype.forEach.call(node.attributes, function (a) {
      const name = a.name, low = name.toLowerCase();
      if (low.indexOf('hint-') === 0) return;
      const hole = holeOf(a.value);
      if (EVENTS[low]) {
        const fn = hole ? lookup(scope, hole) : null;
        if (typeof fn === 'function') el.addEventListener(EVENTS[low], fn);
        return;
      }
      let v;
      if (hole) {
        v = lookup(scope, hole);
        if (low.indexOf('aria-') === 0) v = String(v);
        else if (v === false || v == null) return;
        else if (v === true) v = '';
      } else {
        v = a.value.indexOf('{{') >= 0 ? interp(a.value, scope) : a.value;
      }
      if (low === 'href' && /\.dc\.html$/.test(v)) v = (window.DC_LINKS && window.DC_LINKS[v]) || v.replace(/\.dc\.html$/, '.html');
      if (low === 'value') valueProp = v;
      el.setAttributeNS(a.namespaceURI, name, String(v));
    });
    node.childNodes.forEach(function (c) { proc(c, scope).forEach(function (n) { el.appendChild(n); }); });
    if (valueProp !== undefined && 'value' in el) el.value = valueProp;
    return [el];
  }

  function render() {
    const active = document.activeElement;
    const focusId = active && active.id;
    const selStart = active && active.selectionStart;
    const vals = inst.renderVals ? inst.renderVals() : {};
    const frag = document.createDocumentFragment();
    template.forEach(function (n) { proc(n, vals).forEach(function (x) { frag.appendChild(x); }); });
    host.replaceChildren(frag);
    if (focusId) {
      const el = document.getElementById(focusId);
      if (el) { el.focus(); try { if (selStart != null) el.setSelectionRange(selStart, selStart); } catch (e) { /* not a text field */ } }
    }
  }
  function schedule() {
    if (pending || !inst) return;
    pending = true;
    requestAnimationFrame(function () { pending = false; render(); });
  }

  function boot() {
    host = document.querySelector('x-dc');
    const helmet = host.querySelector('helmet');
    if (helmet) { Array.from(helmet.childNodes).forEach(function (n) { document.head.appendChild(n); }); helmet.remove(); }
    template = Array.from(host.childNodes);
    template.forEach(function (n) { n.remove(); });
    const src = document.querySelector('script[data-dc-script]').textContent;
    const Component = new Function('DCLogic', src + '\nreturn Component;')(DCLogic);
    inst = new Component({});
    render();
    if (inst.componentDidMount) inst.componentDidMount();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot); else boot();
})();
