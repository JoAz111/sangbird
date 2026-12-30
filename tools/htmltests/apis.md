<!doctype html><body><main id=box></main><script>
var log=document.readyState;
document.addEventListener("DOMContentLoaded",function(e){
  if(this===document && e.target===document)log+=":"+document.readyState;
});
window.addEventListener("DOMContentLoaded",function(){log+=":bubble"});
window.addEventListener("load",function(e){
  if(this===window && e.target===document)console.log(log,document.readyState);
});
</script>
<script>
var f=document.createDocumentFragment(),a=document.createElement("a");
a.dataset.someId="x";a.append("child");f.append(a);
var copy=f.cloneNode(true);
document.body.appendChild(copy);
console.log(copy.childNodes.length,f.firstChild!==document.body.lastChild,
 document.body.lastChild.dataset.someId);
try{a.append(a)}catch(e){console.log(e.name)}
</script>
<script>
var box=document.getElementById("box");
box.classList.add("first","next");
box.classList.toggle("first");
box.style.backgroundColor="red";
box.extra={ok:7};
console.log(box.className,box.style.backgroundColor,box.extra.ok);
</script>
<script>
box.innerHTML="<b class='item'>ok</b><i>gone</i>";
var item=box.querySelector(".item");
box.querySelector("i").remove();
box.append("!");
console.log(item.closest("main")===box,item.matches("b"),box.textContent,box.innerHTML);
item.insertAdjacentHTML("afterend","<em>more</em>");
console.log("insert",box.textContent);
</script>
<script>
var rounds=0;
var timer=setInterval(function(){
  rounds++;
  if(rounds===2){clearInterval(timer);console.log("interval",rounds)}
},1);
setTimeout(function(value){console.log("timeout",value)},0,box);
requestAnimationFrame(function(now){console.log("frame",now)});
</script>
