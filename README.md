# تحليل تأخّر الرحلات والتنبؤ بيه

بنحلّل بيانات الرحلات الداخلية في أمريكا من يناير لأبريل ٢٠٢٤. بنستخدم بيانات يناير لمارس عشان نعرف معدلات التأخير والإلغاء حسب الشهر والساعة والمطار وشركة الطيران. بنقارن كمان سرعة أربع طرق لتنفيذ نفس عملية العد، وبندرّب نموذجين يتوقعوا وقت الإقلاع إذا كانت الرحلة هتوصل متأخرة ١٥ دقيقة أو أكتر. بيانات أبريل مخصصة للاختبار النهائي.

## قبل ما تبدأ

نفّذ الأوامر في تيرمنال **Ubuntu 24.04 LTS**. لو جهازك عليه Windows، شغّل Ubuntu جوّه ماكينة افتراضية. التشغيل الموثّق استخدم ٤ معالجات افتراضية وذاكرة ٦ جيجابايت. هتحتاج اتصال إنترنت لتنزيل الحزم وبيانات الرحلات، ومساحة على القرص للبيانات والمخرجات.

## ١. ثبّت المتطلبات ونزّل الريبو

```bash
sudo apt update
sudo apt install git curl python3.12 python3.12-venv openjdk-17-jdk
git clone https://github.com/koko-88/bigdata_fac.git
cd bigdata_fac
```

نفّذ أوامر `bash dev` من فولدر `bigdata_fac` اللي فيه ملف `dev`.

## ٢. جهّز Hadoop

المشروع بيستخدم **Hadoop 3.5.0** على جهاز واحد. خدمة HDFS بتخزّن البيانات، وخدمة YARN بتشغّل مهام المعالجة. لو الاتنين متظبطين عندك بالإصدار المطلوب، فعّل إعدادات Java وHadoop في التيرمنال وانتقل للخطوة ٣.

لتثبيت Hadoop لأول مرة على Ubuntu بمعمارية AMD64، نزّل النسخة الرسمية وفكّها. [أرشيف Hadoop 3.5.0](https://archive.apache.org/dist/hadoop/common/hadoop-3.5.0/)

```bash
mkdir -p "$HOME/opt"
curl -fL https://archive.apache.org/dist/hadoop/common/hadoop-3.5.0/hadoop-3.5.0.tar.gz \
  -o "$HOME/opt/hadoop-3.5.0.tar.gz"
tar -xzf "$HOME/opt/hadoop-3.5.0.tar.gz" -C "$HOME/opt"

export JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
export HADOOP_HOME="$HOME/opt/hadoop-3.5.0"
export HADOOP_CONF_DIR="$HADOOP_HOME/etc/hadoop"
export HADOOP_MAPRED_HOME="$HADOOP_HOME"
export PATH="$JAVA_HOME/bin:$HADOOP_HOME/bin:$HADOOP_HOME/sbin:$PATH"
```

عرّف المتغيرات دي في التيرمنال اللي هتشغّل منه المشروع. لو عايز تفعّلها تلقائيًا مع `dev`، احفظ أوامر `export` في الملف `${XDG_CONFIG_HOME:-$HOME/.config}/bigdata_fac/environment`.

في تثبيت Hadoop الجديد، حط القيم دي في ملفات الإعداد تحت `$HADOOP_CONF_DIR`. ضيف كل إعداد جوّه عنصر `<configuration>`. [دليل Apache لإعداد HDFS وYARN على جهاز واحد](https://hadoop.apache.org/docs/r3.5.0/hadoop-project-dist/hadoop-common/SingleCluster.html)

| الملف | الإعداد | القيمة |
| --- | --- | --- |
| `core-site.xml` | `fs.defaultFS` | `hdfs://localhost:9000` |
| `core-site.xml` | `hadoop.tmp.dir` | `${user.home}/.local/share/bigdata_fac/hadoop` |
| `hdfs-site.xml` | `dfs.replication` | `1` |
| `mapred-site.xml` | `mapreduce.framework.name` | `yarn` |
| `mapred-site.xml` | `mapreduce.application.classpath` | `$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/*:$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/lib/*` |
| `yarn-site.xml` | `yarn.nodemanager.aux-services` | `mapreduce_shuffle` |
| `yarn-site.xml` | `yarn.nodemanager.env-whitelist` | `JAVA_HOME,HADOOP_COMMON_HOME,HADOOP_HDFS_HOME,HADOOP_CONF_DIR,CLASSPATH_PREPEND_DISTCACHE,HADOOP_YARN_HOME,HADOOP_HOME,PATH,LANG,TZ,HADOOP_MAPRED_HOME` |

مثال لشكل الإعداد جوّه ملف XML.

```xml
<property>
  <name>dfs.replication</name>
  <value>1</value>
</property>
```

هيّئ الـNameNode مرة واحدة **على تثبيت HDFS جديد فقط**. لو HDFS موجود وعليه بيانات، كمّل من الخطوة ٣ باستخدام إعداداته الحالية.

```bash
hdfs namenode -format -nonInteractive
```

## ٣. جهّز بيئة Python وشغّل المشروع

شغّل الأوامر دي من فولدر الريبو. الإعداد بينشئ `.venv`، ويثبّت مكتبات Python المطلوبة بالإصدارات المحددة، ومنها PySpark 4.3.0، ويشغّل خدمات Hadoop المحلية. أمر `doctor` بيتأكد إن الإصدارات والخدمات جاهزة.

```bash
bash dev setup && bash dev doctor && bash dev run
```

المشروع بينزّل بيانات مكتب إحصاءات النقل الأمريكي (BTS) تلقائيًا ويشغّل الأربع notebooks بالترتيب. لما يخلص، هتشوف `Completed 4 notebooks.` في التيرمنال. في التشغيلات التالية يكفي `bash dev run` بعد تفعيل إعدادات البيئة.

## هتلاقي النتائج فين؟

كل تشغيل بيحفظ نسخ الـnotebooks بعد التنفيذ، وملف `terminal.log`، وملف `run.json` في فولدر جديد جوّه `results/`. افتح النسخ اللي جوّه فولدر التشغيل عشان تشوف الجداول والرسومات والنتائج.

| الـnotebook | بتعمل إيه؟ |
| --- | --- |
| [تحميل البيانات](01_data_ingestion.ipynb) | تنزّل البيانات وتخزّنها في HDFS. |
| [تنظيف البيانات وتحليلها](02_data_processing_eda.ipynb) | تنظّف البيانات وتطلع جداول ورسومات التأخّر والإلغاء. |
| [مقارنة الأداء](03_performance_benchmark.ipynb) | تقارن Pandas وHadoop MapReduce وSpark RDDs وSpark DataFrames على نفس المدخلات. |
| [التنبؤ بتأخّر الوصول](04_machine_learning.ipynb) | تدرّب النموذجين وتقارنهم بقاعدة التنبؤ الأساسية على بيانات أبريل. |

لو هتشغّل الـnotebooks يدويًا، افتحها بالترتيب اللي فوق باستخدام Python من بيئة `.venv` وشغّل الخلايا من فوق لتحت.

- [تقرير المشروع](Flight_Delay_Analysis_Report.pdf) فيه التحليل ومقارنة الأداء وتقييم النموذجين.
- [أدلة التشغيل الموثّق](flight-delay-evidence.zip) فيها نسخ الـnotebooks بعد التنفيذ والسجلات المشار ليها في التقرير.
- [التفاصيل التقنية](tech_stack.md) فيها إعدادات التشغيل وأدوار المكتبات.
