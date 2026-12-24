const fs=require('fs'), es=require('esbuild');
const read=f=>fs.readFileSync(f,'utf8');
const data=(f,t)=>'data:'+t+';base64,'+fs.readFileSync(f).toString('base64');
const icons=Object.fromEntries(fs.readdirSync('../ui/app-icons').filter(f=>f.endsWith('.png')).map(f=>[f.slice(0,-4),data('../ui/app-icons/'+f,'image/png')]));
const fonts=[['Geist','@fontsource-variable/geist','geist-latin-wght-normal','100 900'],['Mono','@fontsource-variable/geist-mono','geist-mono-latin-wght-normal','100 900'],...[400,500,600,700].map(w=>['Plex','@fontsource/ibm-plex-sans-arabic','ibm-plex-sans-arabic-arabic-'+w+'-normal',w])];
const css=fonts.map(([family,p,f,w])=>'@font-face{font-family:'+family+';font-weight:'+w+';src:url('+data('node_modules/'+p+'/files/'+f+'.woff2','font/woff2')+') format("woff2")}').join('')+read('style.css');
const licenses=[...new Set(fonts.map(x=>x[1])),'@phosphor-icons/react','react','react-dom','motion','radix-ui','class-variance-authority','clsx','tailwind-merge','recharts'].map(p=>{const d='node_modules/'+p+'/';const f=fs.readdirSync(d).find(f=>/^license/i.test(f));return p+'\n'+(f?read(d+f):require('./'+d+'package.json').license)}).join('\n');
const mark=read('Barq.svg').match(/ d="([^"]+)"/)[1]
const icon='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><rect x=".5" y=".5" width="47" height="47" rx="11" fill="#191a1d" stroke="#605331"/><path transform="translate(5.6 4.8) scale(.8)" fill="#ffd43b" fill-rule="evenodd" d="'+mark+'"/></svg>'
fs.writeFileSync('Barq-icon.svg',icon)
const result=es.buildSync({entryPoints:['main.jsx'],bundle:true,write:false,minify:true,legalComments:'inline',jsx:'automatic',define:{BARQ_PATH:JSON.stringify(mark),ICONS:JSON.stringify(icons),'process.env.NODE_ENV':'"production"'}});
fs.writeFileSync('Barq.html','<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="icon" href="'+data('Barq-icon.svg','image/svg+xml')+'"><title>Barq · Preview</title><style>'+css+'</style><div id="root"></div><script>'+result.outputFiles[0].text.replace(/<\/script/gi,'<\\/script')+'</script><!--\n'+licenses.replaceAll('--','- -')+'\n--></html>');

