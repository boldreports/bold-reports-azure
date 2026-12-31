INSERT into {database_name}.BOLDRS_ExportType (Name,IsActive) VALUES ('Text', 1)
;
ALTER TABLE {database_name}.BOLDRS_ScheduleDetail ADD COLUMN ExportSetup text NULL;


CREATE TABLE {database_name}.BOLDRS_UserDefaultCategory(
	Id char(38) NOT NULL,
	UserId int NOT NULL,
	Name varchar(255) NOT NULL,
	Description varchar(1026) NULL,
	IsDefaultCategory tinyint NOT NULL DEFAULT 1,
	IsActive tinyint NOT NULL,
	CreatedById int NOT NULL,
	CreatedDate datetime NOT NULL,
	ModifiedById int NOT NULL,
	ModifiedDate datetime NOT NULL,
	PRIMARY KEY (Id),
	CONSTRAINT FK_UserDefaultCategory_UserId FOREIGN KEY (UserId) REFERENCES {database_name}.BOLDRS_User (Id) ON DELETE CASCADE
) ROW_FORMAT=DYNAMIC
;

CREATE UNIQUE INDEX IX_BOLDRS_UserDefaultCategory_UserId ON {database_name}.BOLDRS_UserDefaultCategory (UserId, IsDefaultCategory)
;

ALTER TABLE {database_name}.BOLDRS_Item DROP FOREIGN KEY BOLDRS_Item_ibfk_2
;
CREATE TABLE {database_name}.BOLDRS_ItemProcessingStatus(
	Id int NOT NULL AUTO_INCREMENT,
	ItemLogTypeId int NOT NULL,
	ItemId Char(38) NOT NULL,
	ViewerId Char(38) NOT NULL,
	ModifiedDate datetime NOT NULL,
	IsActive tinyint NOT NULL,
	ScriptLoadingTime bigint NULL,
	ScriptProcessingTime bigint NULL,
	ReportDownloadTime bigint NULL,
	ParseTime bigint NULL,
	EvaluateTime bigint NULL,
	LayoutTime bigint NULL,
	JsonPrepareTime bigint NULL,
	InternalProcessingTime bigint NULL,
	HTTPRequestTime bigint NULL,
	RenderTime bigint NULL,
	ReportLoadTime bigint NULL,
	TotalReportProcessingTime bigint NULL,
	TotalDataRetrievalTime bigint NULL,
	ReportPreviewStartTime datetime NULL,
	ReportPreviewEndTime datetime NULL,
	UserId int NOT NULL,
	TenantIdentifier varchar(255) NOT NULL,
	PRIMARY KEY (Id))
;

CREATE TABLE {database_name}.BOLDRS_ReportExportMetrics(
	Id int NOT NULL AUTO_INCREMENT,
	ItemId Char(38) NOT NULL,
	UserId int NOT NULL,
	TenantIdentifier varchar(255) NOT NULL,
	ExportId Char(38) NOT NULL,
	ExportType varchar(255) NOT NULL,
	ExportQueuedTime datetime NULL,
	ExportWaitingTimeInQueue decimal(18,6) NULL,
	ExportStartTime datetime NULL,
	ExportEndTime datetime NULL,
	ExportProcessingTime decimal(18,6) NULL,
	ExportStatus varchar(255) NULL,
	TotalExportTime decimal(18,6) NULL,
	ExportFormat varchar(255) NULL,
	ModifiedDate datetime NOT NULL,
	IsActive tinyint NOT NULL,
	PRIMARY KEY (Id))
;


ALTER TABLE {database_name}.BOLDRS_ReportCopyLog ADD COLUMN MappingDetails LONGTEXT NULL;

CREATE TABLE  {database_name}.BOLDRS_ScheduleAttributes(
    Id int NOT NULL AUTO_INCREMENT,
    ScheduleId char(38) NOT NULL,
    CustomAttributes text NOT NULL,
    IsActive tinyint NOT NULL,
    PRIMARY KEY (Id)) ROW_FORMAT=DYNAMIC
;
ALTER TABLE  {database_name}.BOLDRS_ScheduleAttributes ADD FOREIGN KEY(ScheduleId) REFERENCES  {database_name}.BOLDRS_Item (Id)
;

-- Widen RecurrenceInfo so a monthly schedule carrying a list of specific
-- dates/months (or a long relative weekday list) fits in the column.
ALTER TABLE {database_name}.BOLDRS_ScheduleDetail MODIFY COLUMN RecurrenceInfo LONGTEXT NOT NULL;

-- Add the new Report level 'Publish' permission access and map it to the report permission entities.
INSERT into {database_name}.BOLDRS_PermissionAccess (Name, AccessId, IsActive) SELECT 'Publish', 32, 1 FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM {database_name}.BOLDRS_PermissionAccess WHERE AccessId = 32)
;
INSERT into {database_name}.BOLDRS_PermissionAccEntity (PermissionEntityId, PermissionAccessId, IsActive) SELECT 1, pa.Id, 1 FROM {database_name}.BOLDRS_PermissionAccess pa WHERE pa.AccessId = 32 AND NOT EXISTS (SELECT 1 FROM {database_name}.BOLDRS_PermissionAccEntity WHERE PermissionEntityId = 1 AND PermissionAccessId = pa.Id)
;
INSERT into {database_name}.BOLDRS_PermissionAccEntity (PermissionEntityId, PermissionAccessId, IsActive) SELECT 2, pa.Id, 1 FROM {database_name}.BOLDRS_PermissionAccess pa WHERE pa.AccessId = 32 AND NOT EXISTS (SELECT 1 FROM {database_name}.BOLDRS_PermissionAccEntity WHERE PermissionEntityId = 2 AND PermissionAccessId = pa.Id)
;
INSERT into {database_name}.BOLDRS_PermissionAccEntity (PermissionEntityId, PermissionAccessId, IsActive) SELECT 3, pa.Id, 1 FROM {database_name}.BOLDRS_PermissionAccess pa WHERE pa.AccessId = 32 AND NOT EXISTS (SELECT 1 FROM {database_name}.BOLDRS_PermissionAccEntity WHERE PermissionEntityId = 3 AND PermissionAccessId = pa.Id)
;
-- Grant the System Administrator group full Publish access on all reports.
INSERT into {database_name}.BOLDRS_GroupPermission (PermissionAccessId, PermissionEntityId, ItemId, SettingsTypeId, ItemTypeId, ScopeGroupId, GroupId, IsActive) SELECT pa.AccessId, 1, NULL, NULL, NULL, NULL, 1, 1 FROM {database_name}.BOLDRS_PermissionAccess pa WHERE pa.AccessId = 32 AND NOT EXISTS (SELECT 1 FROM {database_name}.BOLDRS_GroupPermission WHERE GroupId = 1 AND PermissionEntityId = 1 AND PermissionAccessId = pa.AccessId AND IsActive = 1)
;

ALTER TABLE {database_name}.BOLDRS_ScheduleLog ADD COLUMN ExportExecutionInfo longtext NULL;
CREATE TABLE {database_name}.BOLDRS_ActiveViewerSessions(
	Id int NOT NULL AUTO_INCREMENT,
	UserID int NOT NULL,
	ReportID char(38) NOT NULL,
	ViewerToken varchar(255) NULL,
	ModifiedDateTimeUtc datetime NOT NULL,
	ExpireDateTimeUtc datetime NOT NULL,
	PRIMARY KEY (Id))
;
CREATE INDEX IX_BOLDRS_ActiveViewerSessions_ViewerToken ON {database_name}.BOLDRS_ActiveViewerSessions (ViewerToken);
CREATE INDEX IX_BOLDRS_ActiveViewerSessions_ExpireDateTimeUtc ON {database_name}.BOLDRS_ActiveViewerSessions (ExpireDateTimeUtc);