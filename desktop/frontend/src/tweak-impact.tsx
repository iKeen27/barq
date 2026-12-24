import {useEffect, useState, type RefObject} from 'react';

type Evidence = {
  numbers: string[];
  source: string;
  ar: string;
  en: string;
};

export const gameSearch:Record<string,string>={Hags:'Fortnite CS2 فورت نايت فورتنايت',PowerPlans:'CS2',GameMode:'CS2',FortniteGraphics:'Fortnite فورت نايت فورتنايت'};
const published: Record<string,Evidence> = {
  GameMode: {
    numbers:['CS2 · OFF → ON','Avg FPS   894.4 → 900.1  (+0.6%)','1% Low    284.7 → 287.8  (+1.1%)'],
    source:'9Erza · CS2 Optimization Guide · 7800X3D',
    ar:'ثلاث جولات لكل حالة بدقة 1280×960. ما وجدنا مقارنة مماثلة موثّقة في Fortnite.',
    en:'Three runs per state at 1280×960. No comparable Fortnite test verified.'
  },
  Hags: {
    numbers:['Fortnite · ON → OFF','Avg FPS   271.8 → 197.3  (−27.4%)','1% Low    131.3 → 79.3   (−39.6%)'],
    source:'MyPCbottleneck · Asif (2026) / 9Erza',
    ar:'ثقة منخفضة جدًا. العتاد وعدد الجولات غير مذكورين. في تجربة CS2 أخرى انخفض المتوسط 0.7% فقط.',
    en:'Very low confidence. Hardware and run count missing. A separate CS2 test saw just a 0.7% drop.'
  },
  PowerPlans: {
    numbers:['CS2                 FPS    1% Low','Balanced           894.8   285.1','High Performance   890.6   284.1','Ultimate           892.8   281.7'],
    source:'9Erza · CS2 Optimization Guide · 7800X3D',
    ar:'الفروق صغيرة على جهاز واحد. التجربة ما قاست استهلاك الكهرباء.',
    en:'Small differences on one PC. Power consumption was not measured.'
  },
  Hibernation: {
    numbers:['16 GiB RAM · 512 GiB SSD','≈ 6.4 GiB  (1.25%)'],
    source:'Microsoft · System Power States',
    ar:'مثال لمساحة القرص عند إلغاء ملف كامل بحجمه الافتراضي. الحجم الفعلي يختلف. يتوقف الإسبات وبدء التشغيل السريع.',
    en:'Example disk space freed for a default full file. Actual size varies. Hibernation and Fast Startup stop working.'
  },
  WidgetsPackage: {
    numbers:['Windows 11 25H2','WebView2 ≈ 134 MB · Native ≈ 51 MB'],
    source:'xakpc.dev · 2026',
    ar:'استهلاك الذاكرة أثناء تشغيل نسختين مختلفتين من اللوحة. لم يُقَس التوفير بعد الإزالة.',
    en:'Memory used by two board versions while running. Savings after removal were not measured.'
  }
};

const notes: [string,string,string][] = [
 ["WindowedGames","قارن زمن الإطار في نفس المشهد ووضع النافذة. قد تختلف سلاسة العرض حتى لو تقارب متوسط الإطارات.","Compare frame times in the same scene and window mode. Similar average FPS can hide uneven frame delivery."],
 ["Vrr","راقب تمزّق الصورة عند نفس حد الإطارات. تحسّن السلاسة وحده ما يعني أن اللعبة تنتج إطارات أكثر.","Look for tearing at the same FPS cap. Smoother presentation alone does not mean the game renders more frames."],
 ["EthernetInterrupt","تقليل تجميع التنبيهات قد يسرّع معالجة الحزم ويزيد عمل المعالج. قارن التأخير واستهلاك CPU عند نفس حجم النقل.","Less batching may process packets sooner at a higher CPU cost. Compare latency and CPU use at the same traffic rate."],
 ["Scheduling","التفضيل المحفوظ ما يوضح كيف يتوزع وقت المعالج فعليًا. قارن استجابة التطبيق مع نفس حمل الخلفية.","The saved preference cannot show actual CPU time allocation. Compare foreground responsiveness under the same background load."],
 ["TimerRequests","الطلب يتغيّر حسب التطبيقات المفتوحة. قارن استهلاك الطاقة وقت الخمول مع تشغيل التطبيق المعني ثم إغلاقه.","Requests vary with running apps. Compare idle power with the relevant app open and closed."],
 ["SysMain","راقب نشاط القرص ووقت فتح نفس التطبيق. انخفاض نشاط الخلفية قد يصاحبه بطء في فتح البرامج.","Compare disk activity and launch time for the same app. Less background activity may come with slower launches."],
 ["Mpo","راقب الوميض أثناء تكرار نفس الحركة في التطبيق المتأثر. اختفاء الوميض ما يثبت زيادة الإطارات.","Repeat the same action in the affected app and watch for flicker. A stable image alone does not establish an FPS gain."],
 ["Hvci","الفحص يعرض حالة حماية الذاكرة فقط. تعطيلها يقلّل الحماية، وما عندنا تقدير موثوق لمكسب الأداء على جهازك.","This check only reports Memory Integrity status. Turning it off reduces protection. There is no verified performance estimate for this PC."],
 ["MsiMode","طريقة إرسال التنبيه وحدها ما تحدد زمن الاستجابة. قارن تأخير الجهاز تحت نفس الحمل ومع نفس التعريف.","Interrupt mode alone cannot predict latency. Compare device response under the same load and driver version."],
 ["LongPaths","الفائدة تظهر إذا نجح التطبيق في فتح أو نسخ مسار طويل كان يرفضه. ما تنطبق هنا نسبة توفير للمساحة.","Check whether the app can open or copy a previously rejected long path. This compatibility setting has no disk savings percentage."],
 ["LockScreen","تقدر تختصر خطوة قبل تسجيل الدخول، وتظل المصادقة مطلوبة. ما فيه توفير موارد قابل للتقدير هنا.","This can save a step before sign-in. Authentication is still required. There is no meaningful resource estimate."],
 ["LogonBlur","يتغيّر وضوح خلفية تسجيل الدخول. ما عندنا دليل على أثر مستمر بعد دخول سطح المكتب.","This changes background clarity at sign-in. No ongoing desktop performance effect has been verified."],
 ["NewOutlook","وجود Outlook في حسابك ما يعني أنه شغّال. راجع استهلاك الذاكرة لعملياته في إدارة المهام.","Registration alone does not show whether Outlook is running. Check its active processes in Task Manager for memory use."],
 ["StartBing","قارن الاقتراحات عند البحث عن نفس العبارة. الإعداد المحفوظ وحده ما يحدد حجم البيانات المنقولة.","Compare suggestions for the same search. The saved setting alone cannot quantify network traffic."],
 ["ExplorerHome","إخفاء الصفحة يختصر قائمة التنقل. ملفاتك تبقى في مكانها، فلا تتحرر مساحة قرص.","Hiding Home shortens the navigation list. Your files stay in place, so this frees no disk space."],
 ["ExplorerGallery","إخفاء المعرض يغيّر قائمة التنقل فقط. حجم الصور على القرص يبقى نفسه.","Hiding Gallery changes navigation only. Your photos still occupy the same disk space."],
 ["ShutUp10","فتح موقع الناشر ما يطبّق إعدادات الخصوصية. الأثر يعتمد على الخيارات التي تختارها داخل الأداة.","Opening the publisher page applies no privacy settings. The effect depends on the options you choose in the tool."],
 ["PerformanceEffects","قارن استجابة النوافذ عند التصغير والتكبير. اختصار الحركة قد يعطي إحساسًا بالسرعة دون تغيير أداء اللعبة.","Compare minimizing and restoring windows. Shorter animations can feel faster without changing game performance."],
 ["EdgeFeed","قارن حجم البيانات عند فتح تبويب جديد بنفس إعدادات المتصفح. يتغير حجم الأخبار والصور مع كل تحميل.","Compare data transferred on new tabs with other browser settings held constant. News and image sizes vary between loads."],
 ["RecallSnapshots","افصل بين مساحة اللقطات الموجودة ونموها مستقبلًا. فحص السياسة ما يحذف اللقطات أو يقيس حجمها.","Separate existing snapshot storage from future growth. Reviewing policy neither measures nor deletes saved snapshots."],
 ["RestorePoint","إنشاء نقطة استعادة قد يستهلك مساحة إضافية. راجع المساحة المستخدمة في حماية النظام قبل الإنشاء وبعده.","Creating a restore point may use more disk space. Compare storage use in System Protection before and after creation."],
 ["BitLocker","قراءة حالة التشفير ما تفك تشفير القرص أو تحرّر مساحة. ما نقدر نستنتج سرعة القرص من حالة الحماية.","Checking protection leaves encryption and disk space unchanged. Protection status alone cannot predict disk speed."],
 ["ConsumerFeatures","راجع ظهور الاقتراحات الجديدة. تقييدها ما يزيل البرامج المثبتة أو يحرر مساحتها تلقائيًا.","Check whether new suggestions appear. Restricting promotions does not automatically remove existing apps or reclaim their space."],
 ["FolderDiscovery","قارن وقت ظهور محتويات نفس المجلد عند فتحه أكثر من مرة. عدد الملفات والصور المصغّرة يؤثر على النتيجة.","Time repeated opens of the same folder. File count and thumbnail generation can affect the result."],
 ["StoreSearch","وجود قيد على إنشاء الملفات ما يوضح عدد طلبات البحث أو حجم التنزيل. الفحص وحده ما يحرّر مساحة.","A file creation rule reveals neither search volume nor download size. The check itself frees no space."],
 ["CompanionApps","يعتمد حجم بيانات الجهاز على الملحق المتصل. قارن التنزيل عند توصيل نفس الملحق في ظروف متشابهة.","Device metadata varies by accessory. Compare downloads for the same accessory under similar conditions."],
 ["ServiceStartup","قارن الخدمات اللي تعمل الآن واستهلاكها الفعلي. وضع بدء التشغيل وحده ما يكفي لتقدير الذاكرة.","Check which services are running and their actual use. Startup mode alone cannot predict memory usage."],
 ["Wpbt","الفحص يعرض السياسة المحفوظة فقط. وجود القيد ما يثبت أن برنامج الشركة المصنّعة كان يعمل أو يستهلك موارد.","The check reports the saved policy. A restriction alone cannot show whether vendor software was running or using resources."],
 ["AdobeHosts","وجود إعادة توجيه محلية ما يثبت حصول اتصالات فعلية. قارن حركة الشبكة عند تنفيذ نفس المهمة في تطبيق Adobe.","Local redirects do not show actual connection attempts. Compare network traffic for the same task in the Adobe app."],
 ["HardwareUtc","راجع تطابق الوقت بعد تبديل نظام التشغيل. الفائدة هنا دقة الساعة، وما تنطبق نسبة توفير موارد.","Check clock accuracy after switching operating systems. A resource savings percentage does not apply."],
 ["ReservedStorage","الحجم المحجوز للتحديثات يختلف عن المساحة المتاحة الآن. راجع القراءتين في إعدادات التخزين.","Space reserved for updates differs from currently available disk space. Check both readings in Storage settings."],
 ["LogitechAssistant","قيد المجلد ما يوضح إذا كان المساعد يعمل حاليًا. راجع عمليات Logitech بعد تسجيل الدخول لقياس استهلاكها.","A folder rule cannot show whether the assistant is running. Check Logitech processes after sign-in for actual usage."],
 ["RazerInstaller","قيود التثبيت ما تقيس استهلاك برامج Razer الموجودة. راجع العمليات النشطة بعد توصيل الملحق.","Installer restrictions do not measure installed Razer software. Inspect running processes after connecting the accessory."],
 ["RdpWarnings","الفحص يوضح حالة التنبيهات قبل الاتصال. ما يغيّر الحماية أو يقيس سرعة جلسة سطح المكتب البعيد.","The check reports pre-connection warnings. It leaves protections unchanged and does not measure remote session speed."],
 ["ServiceHostSplit","عدد عمليات استضافة الخدمات ما يكفي للحكم على التوفير. قارن إجمالي الذاكرة المستخدمة مع نفس الخدمات النشطة.","Process count alone cannot show savings. Compare total memory use with the same services active."],
 ["NotificationCenter","تغيير ظهور التنبيهات ما يوقف التطبيقات المرسلة. راجع استهلاك التطبيق نفسه إذا كان هدفك تخفيف حمل الخلفية.","Changing notification visibility leaves sending apps running. Check each app’s usage to assess background load."],
 ['FortniteGraphics','قد يفيد إذا كانت Fortnite تستخدم الكرت المدمج. ما وجدنا قياسًا يعزل أثر اختيار الكرت وحده.','May help if Fortnite uses integrated graphics. No isolated estimate for this preference.'],
 ['BackgroundRecording','قد يقل حمل الترميز عند إيقاف التسجيل النشط. يختلف الأثر حسب الترميز ودقة التسجيل.','Stopping active capture may reduce encoding work. The impact depends on codec and resolution.'],
 ['AdapterDns','قارن وقت حل أسماء النطاقات على نفس المحول. تغييره وحده لا يضمن انخفاض Ping داخل المباراة.','Compare lookup times on the same adapter. A faster lookup does not guarantee lower in-game ping.'],
 ['DeliveryOptimization','راجع حجم الرفع للأجهزة الأخرى في مراقب النشاط. إيقاف المشاركة قد يزيد التنزيل المباشر.','Check peer uploads in Activity Monitor. Disabling sharing may increase direct downloads.'],
 ['PreferIpv4 Ipv6Components Teredo','يعتمد التأخير على المسار والخادم. قارن زمن الاتصال بنفس الوجهة قبل التعديل وبعده.','Latency varies by route and server. Compare the same destination before and after.'],
 ['PointerPrecision','قد تتجاهل ألعاب Raw Input تسارع المؤشر. ما فيه مكسب إطارات موثّق.','Raw-input games may bypass pointer acceleration. No verified FPS gain.'],
 ['WidgetsButton','إخفاء الزر ما يقيس استهلاك اللوحة ولا يثبت توقفها.','Hiding the button does not establish that the board stopped using resources.'],
 ['ActivityHistory LocationAccess OptionalDiagnostics AdvertisingId PersonalizedOffers AppLaunchTracking SettingsSuggestedContent','خيار خصوصية. ما وجدنا قياسًا يعزل أثره على الإطارات أو الذاكرة.','Privacy choice. No isolated frame-rate or memory result verified.'],
 ['TemporaryFiles StorageSense CleanupRecommendations','المساحة تعتمد على الملفات المحددة. راجع حجمها في صفحة الصيانة قبل التنظيف.','Space depends on the selected files. Review their size in Maintenance first.'],
 ['WindowsColors ExplorerExtensions ExplorerHiddenItems TaskbarAlignment TaskView EndTask AlwaysShowScrollbars StartRecommendations StickyKeys BatteryPercentage TaskbarSearch WindowSnapping ClassicContextMenu ExplorerStartup SettingsHome StartLayout StartupNumLock BsodVerbose LogonVerbose','يغيّر العرض أو طريقة الاستخدام. ما فيه نسبة توفير تنطبق هنا.','Changes presentation or input. A savings percentage does not apply.'],
 ['XboxStartup EdgeStartupBoost EdgeBackgroundApps BraveBackgroundApps BraveBackground BackgroundApps CopilotStartup SearchIndexing OneDriveSync','يعتمد الأثر على البرامج النشطة. قارن CPU وRAM بعد تسجيل الدخول بنفس البرامج.','Depends on active processes. Compare CPU and RAM after sign-in with the same apps.'],
 ['PcieAc PcieDc DisplayTimeoutAc DisplayTimeoutDc UsbSuspend S0Network S3Sleep EthernetEee EthernetGreen EthernetUltraLow','استهلاك الطاقة يعتمد على العتاد ووقت الخمول. يلزم قياسه على نفس الجهاز.','Power use depends on hardware and idle time. Measure it on the same device.'],
 ['RemoveCopilot RemoveRecall RemoveEdge RemoveOneDrive AppxRemoval','تختلف المساحة حسب الحزمة والمكوّنات المشتركة. لا يوجد تقدير ثابت لتحسّن الألعاب.','Space varies by package and shared components. No fixed gaming gain is known.']
];
const byId=new Map(notes.flatMap(([ids,ar,en])=>ids.split(' ').map(id=>[id,{ar,en}] as const)));

export function Impact({id,rtl,start}:{id:string;rtl:boolean;start?:RefObject<number>}) {
  const [shown,setShown]=useState(!start);
  useEffect(()=>{
    if(!start)return;
    const timer=window.setTimeout(()=>setShown(true),Math.max(0,900-(performance.now()-start.current)));
    return ()=>window.clearTimeout(timer);
  },[start]);
  if(!shown)return null;
  const example=published[id];
  const note=example??byId.get(id);
  return <span className="impact">
    <strong>{example?(id==='Hibernation'?(rtl?'مثال حسابي لمساحة القرص':'Illustrative disk estimate'):(rtl?'مثال منشور على جهاز آخر':'Published example · Other hardware')):(rtl?'الأثر المتوقع':'Expected impact')}</strong>
    {example?.numbers.map(n=><bdi key={n} dir="ltr">{n}</bdi>)}
    <span>{note?note[rtl?'ar':'en']:(rtl?'ما وجدنا قياسًا منفصلًا يكفي لتقدير التوفير.':'No isolated savings estimate verified.')}</span>
    {example&&<small dir="ltr">{example.source}</small>}
  </span>;
}
