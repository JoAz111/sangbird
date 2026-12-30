<!doctype html><body><script>
function mk(){var n=document.createElement("div");n.addEventListener("ping",function(){});return n}
var k=mk();for(var i=0;i<6000;i++)mk();
k.dispatchEvent(new Event("ping"));
console.log("listeners",i,k.tagName);
</script>
