for each csv :




checks i choose for data quality & preprocessing   :

Missing Values	عدد ونسبة القيم المفقودة لكل عمود
Duplicates	عدد السجلات المتكررة
Invalid Numeric Values	القيم السالبة أو غير الصالحة في الأعمدة الرقمية
Invalid Flags	القيم المخالفة لـ0 و1
Reference Integrity	هل Airport IDs موجودة في جدول المرجع؟
Invalid Data Types	هل البيانات قابلة للقراءة بالـData Types المطلوبة؟
Outliers	هل فيه قيم متطرفة محتاجة مراجعة؟ 


what to do  :
1-duplicates  --> drop exact row duplicates 
- يعرض العدد قبل الحذف.
- يعرض نسبة التكرار.

nulls :
action :drop entirely empty only 

مثلًا:
Column	Missing	Missing %	Status
DivArrDelay	547,271	100%	Entirely Empty
DivDistance	547,271	100%	Entirely Empty
Div1Airport	547,271	100%	Entirely Empty
DepDelay	19,858	3.63%	Partially Missing



2-Invalid Numeric Values & Invalid Flags --> correct invalid numeric values
C. Invalid Numeric Values & Flags
هنا فيه تفصيلة مهمة جدًا.

مش كل Negative Value تعتبر Invalid.
Column	Negative Values
DepDelay	مسموح، معناها المغادرة مبكرًا
ArrDelay	مسموح، معناها الوصول مبكرًا
TaxiOut	غير مسموح
Distance	غير مسموح
CRSElapsedTime	غير مسموح

بالنسبة للـFlags:

Cancelled, Diverted, DepDel15, ArrDel15
القيم المقبولة هي 0 و1 فقط.

المطلوب:
- عرض كل قيمة غير صالحة.
- تحديد العمود والعدد والعينة من القيم المخالفة.
- تصحيح القيم غير الصالحة بتحويلها إلى NULL، بدل اختراع قيمة بديلة مثل صفر.
- الاحتفاظ بالقيم السالبة الصحيحة في أعمدة التأخير.

3-Invalid Data Types --> correct invalid data types to be appropriate them in  next phases



4- for Unmatched Airport IDs : 
Reference Repair Workflow
Flight Dataset
OriginAirportID + DestAirportID
Reference Integrity Check
تحديد الـIDs غير الموجودة في Airport Lookup
Official BTS Reference Lookup
البحث عن الـAirport ID والـAirport Description الصحيح
Reference Data Repair
إصلاح الـLookup وإعادة الـJoin بالسجلات المتأثرة

output 
Repaired Rows	عدد الـRows المتأثرة بالإصلاح
Unresolved Rows	عدد الـRows اللي لسه فيها مشكلة

action --> drop unresolved rows 


5- chart for numeric columns to show outliers obviously
 F. Outliers Visualization
أنت كتبت Chart للـNumeric Columns، وده صح، لكن محتاجين نحدد نوع الرسم ونطاقه.
- Box Plot لكل Continuous Numeric Column.
- كل CSV مستقل.
- إظهار القيم المتطرفة بوضوح.
 Outlier. قبل م اقووولك 







