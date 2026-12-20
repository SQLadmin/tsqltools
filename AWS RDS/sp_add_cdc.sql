-- 2026-12-20 v1.1: Preserve schema and Unicode identifiers. Preview selected tables before activation.
/*****************************************************************
                 -------------------------------------
                 tsqltools - RDS Add CDC
                 -------------------------------------
Description: This stored procedure will help you to enable CDC on 
all the exsiting tables. You have to run this store procedure on the 
database where you need to add the tables. It won't support Cross 
database's tables.

How to Run: If you want to enable CDC on the tables which 
all are in DBAdmin database,

USE DBAdmin
GO
EXEC dbo.sp_add_cdc 'DBAdmin' -- preview. Pass @apply=1 to enable CDC.

-------------------------------------------------------------------

Version: v1.0 
Release Date: 2018-02-09
Author: Bhuvanesh(@SQLadmin)
Feedback: mailto:r.bhuvanesh@outlook.com
Updates: https://github.com/SqlAdmin/tsqltools/
Blog: http://www.sqlgossip.com/automatically-enable-cdc-in-rds-sql-server/
License: GPL-3.0
  tsqltools is free to download.It contains Tsql stored procedures 
  and scripts to help the DBAs and Developers to make job easier
(C) 2017
*******************************************************************/  

-- READ THE DESCRIPTION BEFORE EXECUTE THIS ***
IF OBJECT_ID('dbo.sp_add_cdc') IS NULL
  EXEC ('CREATE PROCEDURE dbo.sp_add_cdc AS RETURN 0;');
GO

ALTER PROCEDURE dbo.sp_add_cdc
    @cdcdbname sysname,
    @apply bit = 0
AS
BEGIN
    SET NOCOUNT ON;
    IF @cdcdbname IS NULL OR @cdcdbname <> DB_NAME()
        THROW 50001, 'Run from the named target database.', 1;

    SELECT s.name AS schema_name, t.name AS table_name,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM sys.indexes i
                 WHERE i.object_id=t.object_id AND i.is_primary_key=1)
                 THEN 1 ELSE 0 END AS bit) AS net_changes
    INTO #targets
    FROM sys.tables t JOIN sys.schemas s ON s.schema_id=t.schema_id
    WHERE t.is_ms_shipped=0 AND t.is_tracked_by_cdc=0 AND s.name <> N'cdc';

    IF ISNULL(@apply,0)=0
    BEGIN
        SELECT * FROM #targets ORDER BY schema_name, table_name;
        RETURN;
    END;
    IF EXISTS (SELECT 1 FROM sys.databases WHERE database_id=DB_ID() AND is_cdc_enabled=0)
        EXEC msdb.dbo.rds_cdc_enable_db @cdcdbname;
    DECLARE @s sysname, @t sysname, @net bit;
    DECLARE targets CURSOR LOCAL FAST_FORWARD FOR SELECT * FROM #targets;
    OPEN targets;
    FETCH NEXT FROM targets INTO @s,@t,@net;
    WHILE @@FETCH_STATUS=0
    BEGIN
        EXEC sys.sp_cdc_enable_table @source_schema=@s, @source_name=@t,
             @role_name=NULL, @supports_net_changes=@net;
        FETCH NEXT FROM targets INTO @s,@t,@net;
    END;
    CLOSE targets;
    DEALLOCATE targets;
END;
GO
