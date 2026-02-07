USE kupatcholim;
GO
-- פרוצדורה שמנסה להכניס רופא חדש למערכת
alter PROCEDURE enterdoctor 
    @first_name VARCHAR(20),
    @last_name VARCHAR(20),
    @phone VARCHAR(15),
    @specialty VARCHAR(50),
    @working_hours VARCHAR(50)
AS
BEGIN
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM doctors WHERE phone = @phone)
        BEGIN
            INSERT INTO doctors (first_name, last_name, phone, specialty, working_hours)
            VALUES (@first_name, @last_name, @phone, @specialty, @working_hours);
            PRINT 'הרופא נוסף בהצלחה';
        END
        ELSE
      BEGIN
            PRINT 'הרשומה כבר קיימת בטבלה';
       END
    END TRY
    BEGIN CATCH
        PRINT 'שגיאה במהלך הכנסת הנתונים: ' + ERROR_MESSAGE();
    END CATCH
END;
GO

EXEC enterdoctor 
    @first_name = 'רחלי', 
    @last_name = 'ורנר', 
    @phone = '0533159911', 
    @specialty = 'דיקור סיני', 
    @working_hours = 'ראשון-חמישי 08:00-16:00';

	----פרוצדרורה שבודקת אם אפשר לקבוע תור, איך? היא בודקת אם רופא ספציפי נמצא בסניף שאני רוצה ואם כן קובעת תור
	----יצירת פונקציה שבודקת האם הרופא שאני רוצה נמצא בסניף שאני רוצה
	create function dbo.fn_tor (@snif int,@doctor int)
	returns int	
	as
	begin
	declare @result int
    IF EXISTS (SELECT 1 FROM doctors WHERE doctor_id = @doctor AND snif_id = @snif)
        SET @result = 1;
    ELSE
        SET @result = 0;

    RETURN @result;
END;
----יצירת הפרוצדורה שמקיימת את הבדיקה
----שימוש בטרנזקציה
	CREATE PROCEDURE ScheduleAppointment
    @patient_id INT,
    @doctor_id INT,
    @snif INT,
    @appointment_time DATETIME,
    @medication_id INT
AS
BEGIN
begin tran
    IF dbo.fn_tor(@snif, @doctor_id) = 1
    BEGIN
        INSERT INTO Appointments (doctor_id, patient_id, appointment_time, medication_id)
        VALUES (@doctor_id, @patient_id, @appointment_time, @medication_id);
        PRINT 'התור נקבע בהצלחה';
		commit
    END
    ELSE
    BEGIN
        PRINT 'מצטערים, אין באפשרותינו לקבוע תור - הרופא לא עובד בסניף זה';
		rollback
    END
END;
GO
exec ScheduleAppointment
    @patient_id = 6,  
    @doctor_id = 6,    
    @snif = 7,         
    @appointment_time = '2025-03-01 10:00',
    @medication_id = null;


	
---פונקציה שבודקת האם יש תרופה בבית המרקחת לבעיה של המטופל
	create function dbo.fn_medicition (@sick varchar (50))
	returns varchar (50)
	as
	begin
	declare @result varchar (50)
if exists (select 1 from medications m where m.help_for=@sick)
set @result='התרופה נמצאת במלאי'
    ELSE
set @result='מצטערים אבל אין'	
  
    RETURN @result;
END;
go
---drop function dbo.fn_medicition
declare @sick varchar(50)
select dbo.fn_medicition('הקלת חרדה')

---פרוצדורה שבודקת עי פרוצדורה נוספת איזה תרופות יורדות במחיר כי התקוף שלהן מתקרב
ALTER PROCEDURE pr_check_expiration_date
AS
BEGIN
    -- יוצרת רשימה של תרופות שהתוקף שלהן עבר ב-10 ימים
    SELECT  name
    FROM medications
    WHERE expiration_date <= GETDATE() - 10; -- תוקף קרוב
END;
ALTER PROCEDURE pr_update_medication_price (@medication_name VARCHAR(50))
AS
BEGIN
    -- יוצרת טבלה זמנית לקבלת התוצאות מהפרוצדורה הקטנה
    CREATE TABLE #TempMedications (name VARCHAR(50));

    -- מכניס את הנתונים מהפרוצדורה הקטנה לטבלה הזמנית
    INSERT INTO #TempMedications (name)
    EXEC pr_check_expiration_date;

    -- בודק אם התרופה שהוזנה נמצאת בטבלה הזמנית
    IF EXISTS (SELECT 1 FROM #TempMedications WHERE name = @medication_name)
    BEGIN
        -- אם התרופה נמצאת, עדכון המחיר
        UPDATE medications
        SET price = price * 0.5
        WHERE name = @medication_name;

        PRINT 'המחיר עודכן בהצלחה!';
    END
    ELSE
    BEGIN
        PRINT 'התרופה לא נמצאת ברשימת התרופות עם תוקף קרוב!';
    END

END;
declare @medication_name varchar(50)
exec pr_update_medication_price @medication_name='אופטלגין'

select * from medications







---בדיקה
update  medications
set price=200
where name='אופטלגין'


----יצירת טריגר שמתבסס על הפרוצדורה 
----וכל פעם שהמחיר של תרופה מתעדכן 
----הוא בודק שהמחיר גדול יותר מ30 שקל
---ואם זה קטן מהסכום
----מעדכן את מחיר התרופה למחיר גבוה יותר
alter trigger tr_cheak_price_medications
on medications 
for update
as
if exists (select 1 from inserted where price>=30)
select 'הקניה מאושרת המשך בתשלום'
else
       UPDATE medications
        SET price = 100
        WHERE medications_id IN (SELECT medications_id FROM inserted WHERE price < 30);
go

----משהו לא מהרשימה
-----פונקציה שבודקת מה המחיר המקסימלי של התרופות  בשימוש בVIEW ואומרת אם התרופה שהוכנסה היא עולה הכי יקר
alter function dbo.who_is_max (@name varchar(50))
returns varchar(30)
as
begin
declare @price int
select @price= m.price from medications m
where m.name=@name
DECLARE @max INT;
SELECT @max =ms.max_price
FROM MedicationStats ms;
declare @result varchar(50)
if @price=@max
select @result= 'התרופה הכי יקרה'
else
select @result= 'יש יקרות יותר'
return @result
end
go
declare @name varchar(50)
select dbo.who_is_max('אנטיביוטיקה')


select  m.price from medications m
where m.name='אנטיביוטיקה'

SELECT TOP 1 name, price
FROM medications
ORDER BY price DESC;


-----סלקט שמשתמש בפונקציה
----נשתמש בפונקציה שבודקת האם תרופה היא היא המחיר המקסימלי 
---ונוסיף את הסלקט

select m.name,dbo.who_is_max(m.name) AS price_status from medications m


----VIEW שמציגה את הרופא לכל תור של מטופל
---שימוש ב  JOIN 
create view join_doctors_patients
as
select d.first_name,d.last_name,d.snif_id,a.appointments_id,p.first_name as family,p.last_name as name from doctors d
join appointments a on a.doctor_id=d.doctor_id
join patients p on p.patients_id=a.patient_id

select * from join_doctors_patients

----מכאן והלאה לפי הרשימה 
----שימוש בפונקציה/פרוצדורה/VIEW/טריגר


---שימוש בפונקציות אגרגטיביות
CREATE VIEW MedicationStats
AS
SELECT 
    COUNT(medications_id) AS total_medications,
    AVG(price) AS avg_price,          
    MIN(price) AS min_price,        
    MAX(price) AS max_price          
FROM medications

select * from MedicationStats

----שימוש בGROUP BY
---שימוש בORDER BY
alter VIEW doctors_snifim
AS
SELECT 
    doctor_id, 
    COUNT(DISTINCT snif_id) AS num_of_snifim
FROM doctors
GROUP BY doctor_id;

select  doctor_id, num_of_snifim from doctors_snifim
order by  num_of_snifim desc

--- משהו שלא היה כתוב בדף---ברירת מחדל עבור התרופה שהמטופל קיבל 
	ALTER TABLE Appointments 
ADD CONSTRAINT DF_Medication_Default 
DEFAULT N'לא ידוע' FOR medication_id;


DELETE FROM appointments
WHERE appointments_id= 13;

-----מחיקת נתוני טבלה
truncate table rooms

----שימוש באוניון
select d.first_name,d.last_name,'רופא' as status from doctors d
union
select m.first_name,m.last_name,m.job_title from more_employees m

---יצירת טריגר שבכל הוספה יוסיף לטבלת לוג את הנתונים
create table log(
appointments_id int, 
doctor_id int,
patient_id int,
appointment_time datetime, 
medication_id int
)
create trigger tr_insert_log
on appointments
for insert
as
    INSERT INTO log (appointments_id, doctor_id, patient_id, appointment_time, medication_id)
    SELECT a.appointments_id, a.doctor_id, a.patient_id, a.appointment_time, a.medication_id
    FROM inserted a;
go

select * from log

----שימוש בUPDATE ובJOIN
---נעדכן את טבלת החדרים נשנה את הרופאים שעובדים בכל חדר   
----ונסתמך על טבלת הרופאים לראות שיש התאמה
UPDATE r
SET r.doctor_id = d.doctor_id
FROM rooms r
JOIN doctors d
    ON r.doctor_id = d.doctor_id
WHERE r.floor_number = 3;

select * from rooms

----שימוש בWHILE
----ניצור פונקציה שתקבל שם רופא
-----ותבדוק לפי כמות השעות שהוא עובד ביום
-----כמה תורים הוא יכול להכניס ביום
alter function dbo.how_many_tores (@name varchar(50),@lastname varchar(50))
returns int
as
begin
declare  @result int=0
declare @amount_of_hours int
set @amount_of_hours=( select  d.amount_of_hours from doctors d
where d.first_name=@name and d.last_name=@lastname)
select @amount_of_hours=@amount_of_hours*60
----נגיד שהזמן ההמוצע של תור הוא 20 דקות
while (@amount_of_hours>=20)
begin
 set @amount_of_hours=@amount_of_hours-20
set @result=@result+1
end
return @result
end
go

select dbo.how_many_tores('גבריאל','ברק')as amount_of_tores

-----סלקט בתוך סלקט
----לא היה לי רעיון איך לשלב את זה בפונקציה
----והבנתי שהמורה אמרה שאם לא מוצאים אפשר בלי
----השאילתא שולפת את הרופא שיש אליו הכי הרבה תורים

select a.doctor_id,d.first_name,d.last_name,count(a.appointments_id)as amount_of_tores  from appointments a
join doctors d on d.doctor_id=a.doctor_id
group by a.doctor_id,d.first_name,d.last_name
having count(a.appointments_id)=
(select  top 1 count(a.appointments_id) from appointments a
group by doctor_id
)

----שלושת סוגי הסקלט המבוקשים
----left join
select a.patient_id,p.first_name,p.last_name,m.name
from appointments a
join patients p on p.patients_id=a.patient_id
left join medications m on m.medications_id=a.medication_id

----left join where null
select a.patient_id,p.first_name,p.last_name,m.name
from appointments a
join patients p on p.patients_id=a.patient_id
left join medications m on m.medications_id=a.medication_id
where m.name is null

----left join and
select   a.patient_id,p.first_name,p.last_name,m.name
from appointments a
join patients p on p.patients_id=a.patient_id
left join medications m on m.medications_id=a.medication_id and m.name like 'א%'

-----שימוש בCROSS APPLY
select * from appointments a
cross apply(
select  *from medications m 
where m.medications_id=a.medication_id
)m

----outer apply
select * from appointments a
outer apply(
select  *from medications m 
where m.medications_id=a.medication_id
)m

    -----------------sql dynamic
---שליפה ששולפת את כל השדות בבת אחת      
        ---כל טבלה בנפרד
        select 'select'+' ' +STRING_AGG(c.name,',')+' '+'from '+t.name from sys.tables t
        join sys.columns c on t.object_id=c.object_id
        group by t.name





select appointment_time,appointments_id,doctor_id,medication_id,patient_id from appointments
select amount_of_hours,doctor_id,first_name,last_name,phone,snif_id,specialty,working_hours from doctors
select appointment_time,appointments_id,doctor_id,medication_id,patient_id from log
select create_date,expiration_date,help_for,medications_id,name,price from medications
select employees_id,first_name,job_title,last_name,phone,working_hours from more_employees
select first_name,last_name,patients_id,tz from patients
select doctor_id,floor_number,rooms_id from rooms
select building_number,city,snifim_id,street from snifim

