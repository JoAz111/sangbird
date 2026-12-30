<!doctype html><body><p id=out>pending</p><script>
var count=0, keep=document.createElement("strong"), root=document.body;
keep.id="retained";
function cycle(){
  for(var i=0;i<20000;i++){
    var child=document.createElement("b");
    root.appendChild(child);
    root.removeChild(child);
    count++;
  }
}
</script>
<script>cycle()</script><script>cycle()</script>
<script>cycle()</script><script>cycle()</script>
<script>cycle()</script><script>cycle()</script>
<script>cycle()</script><script>cycle()</script>
<script>cycle()</script><script>cycle()</script>
<script>
document.getElementById("out").textContent=keep.id+":"+count;
console.log(keep.id,count);
</script>
