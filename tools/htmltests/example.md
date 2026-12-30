<!doctype html><!--document--><?meta value?>
<body><a>one<p id=p>two</a>three</p>
<div id=d>before<table>mixed<tr><td>cell</table></div>
<script>
var p = document.getElementById("p");
var d = document.getElementById("d");
if (document.doctype.name === "html" && p.firstChild.nodeName === "A") {
  p.setAttribute("adopted", p.textContent);
}
d.setAttribute("fostered", d.firstChild.textContent);
</script>
