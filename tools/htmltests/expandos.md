<!doctype html><body><p id=keep></p><script>
function install(){
  var el=document.getElementById("keep");
  el.foo={v:7};
  el.foo.back=el;
  el.read=function(){return this.foo.v};
}
install();
for(var i=0;i<9000;i++)document.createElement("b").bar={z:i};
</script><script>
var same=document.getElementById("keep");
console.log("expandos",i,same.read(),same.foo.back===same);
delete same.foo;
console.log("deleted",same.foo===undefined);
</script>
