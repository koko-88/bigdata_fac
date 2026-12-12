# تحليل تأخّر الرحلات والتنبؤ بيه

بنحلّل بيانات الرحلات الداخلية في أمريكا من يناير لأبريل ٢٠٢٤. بنستخدم بيانات يناير لمارس عشان نعرف معدلات التأخير والإلغاء حسب الشهر والساعة والمطار وشركة الطيران. بنقارن كمان سرعة أربع طرق لتنفيذ نفس عملية العد، وبندرّب ٤ نماذج (Logistic Regression وSpark GBT وXGBoost وLightGBM) يتوقعوا وقت الإقلاع إذا كانت الرحلة هتوصل متأخرة ١٥ دقيقة أو أكتر. بيانات أبريل مخصصة للاختبار النهائي.

## تشغيل نسخة التسليم

فك الضغط وافتح PowerShell في الفولدر اللي فيه `dev.ps1`. ابدأ من الخطوة 3. النوتبوكس فيها النتائج المحفوظة، وهتلاقي سجل التشغيل وملف المقارنة في `results/final-run/`.

## نزّل وشغّل المشروع لأول مرة

الخطوات دي لـWindows x64. هتحتاج Git for Windows، واتصال إنترنت وقت التجهيز، وCursor أو أي IDE فيه دعم Jupyter.

1. افتح [صفحة المشروع على GitHub](https://github.com/koko-88/bigdata_fac)، واضغط زر **Code**، واختار **HTTPS** وانسخ الرابط.
2. افتح الفولدر اللي عايز تنزّل المشروع فيه. اكتب `powershell` في شريط عنوان الفولدر واضغط Enter. في نافذة PowerShell شغّل الأمرين دول، كل أمر في سطر.

   ```powershell
   git clone https://github.com/koko-88/bigdata_fac.git
   cd bigdata_fac
   ```

3. في نفس النافذة شغّل أمر التجهيز.

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\dev.ps1 setup
   ```

   الأمر بينزّل الداتا في `data/`، ويجهّز Python وJava وHadoop وPySpark والـkernel، ويشغّل HDFS وYARN. لو Windows طلب صلاحيات تشغيل NodeManager، وافق عشان يكمل التجهيز. تشغيل التسليم استخدم Spark وMapReduce محليًا مع HDFS. استنى رسالة `Setup complete`. الأمر ده بيجهّز البيئة بس، وتشغيل خلايا النوتبوكس هيبقى من الـIDE.

4. افتح Cursor أو الـIDE اللي بتستخدمه. من **File → Open Folder** اختار فولدر `bigdata_fac` اللي اتنزّل. افتح أول نوتبوك من فولدر `notebooks`، ومن **Select Kernel** اختار `Python 3.12 (bigdata_fac)`.
5. شغّل خلايا كل نوتبوك من فوق لتحت. ممكن تدوس **Run All** جوّه النوتبوك المفتوحة. استنى كل واحدة تخلص قبل ما تفتح اللي بعدها بالترتيب ده.

   1. [`01_data_ingestion.ipynb`](notebooks/01_data_ingestion.ipynb) بترفع ملفات الداتا لـHDFS وتكتب `results/run.csv`.
   2. [`02_data_processing_eda.ipynb`](notebooks/02_data_processing_eda.ipynb) بتنضّف الداتا وتعرض الجداول والرسومات.
   3. [`03_performance_benchmark.ipynb`](notebooks/03_performance_benchmark.ipynb) بتقارن طرق المعالجة.
   4. [`04_machine_learning.ipynb`](notebooks/04_machine_learning.ipynb) بتدرّب النماذج وتقيّمها.

### لو محتاج تشغّل خطوة لوحدها

| الأمر | بيعمل إيه؟ |
| --- | --- |
| `.\dev.ps1 hadoop` | يجهّز Hadoop 3.5.0 ويشغّل HDFS وYARN. |
| `.\dev.ps1 python` | يجهّز مكتبات Python والـkernel في `.venv`. |
| `.\dev.ps1 setup` | يجهّز الداتا والخدمات والـkernel للتشغيل اليدوي. |
| `.\dev.ps1 doctor` | يفحص الإصدارات والخدمات والبيئة الحالية. |
| `.\dev.ps1 run` | تشغيل اختياري من التيرمنال للأربع notebooks بالترتيب. |

### ترتيب الريبو

- `dev.ps1` بيجهّز البيئة ويشغّل المشروع.
- `scripts/` فيه كود Python والمعالجة بـHadoop Streaming.
- `notebooks/` فيه مراحل التحميل والتحليل ومقارنة الأداء والتنبؤ.
- `data/` فيه ملفات CSV اللي التشغيل بيقرأ منها.
- `.dev/` بيتعمل محليًا وبيحفظ Hadoop وبيانات HDFS وسجلات الخدمات.

## هتلاقي النتائج فين؟

اقرأ الـnotebooks بالترتيب. كل جزء بيبدأ بالخطوة، وبعدها الكود والنتيجة. كل تشغيل بـ`.\dev.ps1 run` بيطبع فولدر جديد جوّه `results/` ويحفظ فيه النسخ المنفّذة من الأربع notebooks.

| الـnotebook | بتعمل إيه؟ |
| --- | --- |
| [تحميل البيانات](notebooks/01_data_ingestion.ipynb) | تقرأ CSV من `data/` وتخزّنها في HDFS. |
| [تنظيف البيانات وتحليلها](notebooks/02_data_processing_eda.ipynb) | تحفظ الداتا المتنضفة في CSV وتطلع جداول ورسومات التأخّر والإلغاء. |
| [مقارنة الأداء](notebooks/03_performance_benchmark.ipynb) | تقارن Pandas وHadoop MapReduce وSpark RDDs وSpark DataFrames على نفس CSV وتكتب نتائج العدّ في CSV. |
| [التنبؤ بتأخّر الوصول](notebooks/04_machine_learning.ipynb) | تدرّب نماذج Logistic Regression وSpark GBT وXGBoost وLightGBM وتقارنهم على بيانات أبريل. |

`terminal.log` فيه خطوات التشغيل وملخص النتائج. `run.csv` فيه مسارات HDFS وبصمات ملفات BTS. للتفاصيل الخاصة بـHadoop Streaming، افتح `hadoop_streaming.log` تحت `benchmark/`.

في التشغيل اليدوي، هتشوف الجداول والرسومات تحت الخلايا اللي طلّعتها. المراحل بتستخدم `results/run.csv` عشان كل مرحلة تلاقي ملفات المرحلة اللي قبلها.

- [التفاصيل التقنية](tech_stack.md) فيها إعدادات التشغيل وأدوار المكتبات.
