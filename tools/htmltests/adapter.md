// Minimal WPT adapter. Print one terminal result per registered callback.
function assert_true(v){if(v!==true)throw "expected true"}
function assert_false(v){if(v!==false)throw "expected false"}
function assert_equals(a,b){if(!Object.is(a,b))throw "different values"}
function assert_not_equals(a,b){if(Object.is(a,b))throw "equal values"}
function assert_greater_than(a,b){assert_true(a>b)}
function assert_unreached(){throw "unreachable"}
function format_value(value){return String(value)}
function assert_throws_js(kind,f){
  try{f()}catch(e){assert_true(e instanceof kind);return}
  throw "missing exception";
}
function assert_array_equals(a,b){
  assert_equals(a.length,b.length);
  for(var i=0;i<a.length;i++)assert_equals(a[i],b[i]);
}
function assert_throws_dom(name,f){
  if(name==="SYNTAX_ERR")name="SyntaxError";
  if(name==="INVALID_CHARACTER_ERR")name="InvalidCharacterError";
  try{f()}catch(e){assert_equals(e.name,name);return}
  throw "missing exception";
}
function test(f){
  console.log("WPT-BEGIN");
  try{f();console.log("WPT-PASS")}catch(e){console.log("WPT-FAIL")}
}
function async_test(f){
  console.log("WPT-BEGIN");
  var ended=false;
  function finish(label){if(!ended){ended=true;console.log(label)}}
  var t={};
  t.done=function(){finish("WPT-PASS")};
  t.step=function(fn){try{fn()}catch(e){finish("WPT-FAIL")}};
  t.step_func=function(fn){return function(){var args=arguments;t.step(()=>fn.apply(this,args))}};
  t.step_func_done=function(fn){return function(){if(fn)t.step_func(fn).apply(this,arguments);t.done()}};
  if(typeof f==="function")t.step(()=>f(t));
  return t;
}
