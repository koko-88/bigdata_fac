# تحليل تأخّر الرحلات والتنبؤ بيه

المشروع بيحلّل الرحلات الداخلية في أمريكا باستخدام ملف `2018.csv` من Kaggle. بنقارن معدلات تأخير المغادرة والوصول والإلغاء، وبنقارن أربع طرق لحساب نفس التجميع. عند الإقلاع، بنقدّر هل الرحلة هتوصل متأخرة 15 دقيقة أو أكتر. [مصدر الداتا](https://www.kaggle.com/datasets/yuanyuwendymu/airline-delay-and-cancellation-data-2009-2018?select=2018.csv)

[المواصفات التقنية](tech_stack.md) هي المرجع لقواعد التنظيف والتحليل والتقييم. [مواصفة مقارنة الأداء](phase3_specs.md) فيها طريقة تشغيل المقارنة وقراءة نتائجها.

## التشغيل على Windows

حط `2018.csv` أو `2018.csv.zip` في `data/`. السكريبت بيتأكد من بصمة الملف وبيجهز ملفّات الأكواد الرسمية. مراجعة مسافات الرحلات (خطوة اختيارية) بتستخدم `data/BTS_MASTER_COORDINATE.csv` لو موجود، وفيه الحقول `AIRPORT, LATITUDE, LONGITUDE, AIRPORT_START_DATE, AIRPORT_THRU_DATE` من [BTS Master Coordinate](https://www.transtats.bts.gov/DL_SelectFields.aspx?QO_fu146_anzr=N8vn6v10+f722146+gnoyr5&gnoyr_VQ=FLL). [مصدر الداتا](https://www.kaggle.com/datasets/yuanyuwendymu/airline-delay-and-cancellation-data-2009-2018?select=2018.csv) · [مصادر BTS](tech_stack.md)

شغّل الأوامر دي من PowerShell 7 في فولدر المشروع.

```powershell
.\dev.ps1 setup
.\dev.ps1 doctor
.\dev.ps1 test
.\dev.ps1 run
.\dev.ps1 2
```

`test` بيشغّل Ruff للـlint والتنسيق وpytest لاختبارات الـmapper والـcombiner والـreducer. `run` بيشغّل كل خلية في الأربع نوتبوكس بالترتيب ويوقف عند أول خطأ. `.\dev.ps1 2` (أو `1` أو `3` أو `4`) بيشغّل النوتبوك دي بس في مكانها ويحفظ الـoutputs، وبيهيّئ الـenvironment ويشغّل HDFS لو مش شغال. لو هتستخدم الـIDE، اختار kernel `Python 3.12 (bigdata_fac)` واعمل **Run All** لكل نوتبوك بالترتيب.

`scripts/mapper.py` و`scripts/reducer.py` هما Hadoop Streaming jobs بتاعة نوتبوك 03. و`scripts/runtime.py` فيه الإعداد المشترك اللي بتستدعيه النوتبوكس: مسارات المشروع، أوامر HDFS، وبدء Spark.

## ترتيب النوتبوكس

الجدول بيوضح دور كل نوتبوك في مواصفات نسخة 2018. استخدم kernel `Python 3.12 (bigdata_fac)`.

| النوتبوك | دوره في نسخة 2018 |
| --- | --- |
| [تحميل الداتا](notebooks/01_data_ingestion.ipynb) | يقرأ `data/2018.csv` ويحفظه في HDFS ويسجل المسار وبصمة الملف. |
| [تنظيف الداتا وتحليلها](notebooks/02_data_processing_eda.ipynb) | يفحص جودة الداتا بـPySpark ويحفظ الجدول النظيف ويطلع جداول Spark SQL ورسومات Plotly. |
| [مقارنة الأداء](notebooks/03_performance_benchmark.ipynb) | يقارن Pandas وHadoop MapReduce وSpark RDDs وSpark DataFrames على نفس الداتا. |
| [التنبؤ بتأخّر الوصول](notebooks/04_machine_learning.ipynb) | يقارن Logistic Regression وLinear SVM على أيام اختبار منفصلة موزّعة على الـ12 شهر. |

`runtime_logs/<run-id>/` فيه نسخ النوتبوكس المنفّذة بكل مخرجاتها، و`terminal.log`، و`run.csv` اللي بيربط مسارات HDFS، ونتايج المقارنة. التشغيل من الـIDE بيستخدم `runtime_logs/run.csv`. كل لوجات الـruntime وكاشاته في فولدر واحد `runtime_logs/runtime/`، وبيانات HDFS المحلية (NameNode في `hdfs_storage/name/` وDataNode blocks في `hdfs_storage/data/`) في فولدر `hdfs_storage/`. لو هتمسح فولدر `runtime_logs` كله، اقفل الـkernels وشغّل `.\dev.ps1 stop` الأول. المراحل هتعيد إنتاج الداتا في HDFS من `data/2018.csv`.
