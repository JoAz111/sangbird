<!doctype html><body><script>
var root=document.body, count=0;
function batch(){
  for(var i=0;i<12500;i++){
    var n=document.createElement("b");
    n.id="key"+count;
    root.appendChild(n);
    if(document.getElementById(n.id)!==n)throw "missing";
    count++;
  }
}
</script>
<script>batch()</script><script>batch()</script>
<script>batch()</script><script>batch()</script>
<script>batch()</script><script>batch()</script>
<script>batch()</script><script>batch()</script>
<script>console.log("lookup",count)</script>
