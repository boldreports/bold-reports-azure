INSERT into BOLDRS_ExportType (Name,IsActive) VALUES (N'Text', 1)
;
ALTER TABLE BOLDRS_ScheduleDetail ADD COLUMN ExportSetup text NULL;


CREATE TABLE BOLDRS_UserDefaultCategory(
    Id uuid PRIMARY KEY NOT NULL,
    SiteId uuid NOT NULL,
    UserId int NOT NULL,
    Name varchar(255) NOT NULL,
    Description varchar(1026) NULL,
    IsDefaultCategory smallint NOT NULL DEFAULT 1,
    IsActive smallint NOT NULL,
    CreatedById int NOT NULL,
    CreatedDate timestamp NOT NULL,
    ModifiedById int NOT NULL,
    ModifiedDate timestamp NOT NULL,
    CONSTRAINT FK_UserDefaultCategory_UserId FOREIGN KEY (UserId) REFERENCES BOLDRS_User (Id) ON DELETE CASCADE)
;

CREATE UNIQUE INDEX IX_BOLDRS_UserDefaultCategory_UserId ON BOLDRS_UserDefaultCategory (UserId, IsDefaultCategory)
;

ALTER TABLE BOLDRS_Item DROP CONSTRAINT IF EXISTS boldrs_item_parentid_fkey
;

CREATE TABLE BOLDRS_ItemProcessingStatus(
	Id SERIAL primary key NOT NULL,
	ItemLogTypeId int NOT NULL,
	ItemId uuid NOT NULL,
	ViewerId uuid NOT NULL,
	ModifiedDate timestamp NOT NULL,
	IsActive smallint NOT NULL,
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
	ReportPreviewStartTime timestamp NULL,
	ReportPreviewEndTime timestamp NULL,
	UserId int NOT NULL,
	TenantIdentifier varchar(255) NOT NULL)
;

CREATE TABLE BOLDRS_ReportExportMetrics(
	Id SERIAL primary key NOT NULL,
	ItemId uuid NOT NULL,
	UserId int NOT NULL,
	TenantIdentifier varchar(255) NOT NULL,
	ExportId uuid NOT NULL,
	ExportType varchar(255) NOT NULL,
	ExportQueuedTime timestamp NULL,
	ExportWaitingTimeInQueue decimal(18,6) NULL,
	ExportStartTime timestamp NULL,
	ExportEndTime timestamp NULL,
	ExportProcessingTime decimal(18,6) NULL,
	ExportStatus varchar(255) NULL,
	TotalExportTime decimal(18,6) NULL,
	ExportFormat varchar(255) NULL,
	ModifiedDate timestamp NOT NULL,
	IsActive smallint NOT NULL)
;


ALTER TABLE BOLDRS_ReportCopyLog ADD COLUMN MappingDetails text NULL
;

CREATE TABLE BOLDRS_ScheduleAttributes(
    Id SERIAL PRIMARY KEY NOT NULL,
    ScheduleId uuid NOT NULL,
    CustomAttributes text NOT NULL,
    IsActive smallint NOT NULL)
;
ALTER TABLE BOLDRS_ScheduleAttributes ADD FOREIGN KEY(ScheduleId) REFERENCES BOLDRS_Item (Id)
;

-- Widen RecurrenceInfo so a monthly schedule carrying a list of specific
-- dates/months (or a long relative weekday list) fits in the column.
ALTER TABLE BOLDRS_ScheduleDetail ALTER COLUMN RecurrenceInfo TYPE TEXT;

-- Add the new Report level 'Publish' permission access and map it to the report permission entities.
INSERT INTO BOLDRS_PermissionAccess (Name, AccessId, IsActive) SELECT N'Publish', 32, 1 WHERE NOT EXISTS (SELECT 1 FROM BOLDRS_PermissionAccess WHERE AccessId = 32)
;
INSERT INTO BOLDRS_PermissionAccEntity (PermissionEntityId, PermissionAccessId, IsActive) SELECT 1, Id, 1 FROM BOLDRS_PermissionAccess WHERE AccessId = 32 AND NOT EXISTS (SELECT 1 FROM BOLDRS_PermissionAccEntity WHERE PermissionEntityId = 1 AND PermissionAccessId = (SELECT Id FROM BOLDRS_PermissionAccess WHERE AccessId = 32))
;
INSERT INTO BOLDRS_PermissionAccEntity (PermissionEntityId, PermissionAccessId, IsActive) SELECT 2, Id, 1 FROM BOLDRS_PermissionAccess WHERE AccessId = 32 AND NOT EXISTS (SELECT 1 FROM BOLDRS_PermissionAccEntity WHERE PermissionEntityId = 2 AND PermissionAccessId = (SELECT Id FROM BOLDRS_PermissionAccess WHERE AccessId = 32))
;
INSERT INTO BOLDRS_PermissionAccEntity (PermissionEntityId, PermissionAccessId, IsActive) SELECT 3, Id, 1 FROM BOLDRS_PermissionAccess WHERE AccessId = 32 AND NOT EXISTS (SELECT 1 FROM BOLDRS_PermissionAccEntity WHERE PermissionEntityId = 3 AND PermissionAccessId = (SELECT Id FROM BOLDRS_PermissionAccess WHERE AccessId = 32))
;
-- Grant the System Administrator group full Publish access on all reports.
INSERT INTO BOLDRS_GroupPermission (PermissionAccessId, PermissionEntityId, ItemId, SettingsTypeId, ItemTypeId, ScopeGroupId, GroupId, IsActive) SELECT pa.AccessId, 1, NULL, NULL, NULL, NULL, g.Id, 1 FROM BOLDRS_PermissionAccess pa CROSS JOIN BOLDRS_Group g WHERE pa.AccessId = 32 AND g.Name = 'System Administrator' AND NOT EXISTS (SELECT 1 FROM BOLDRS_GroupPermission gp WHERE gp.GroupId = g.Id AND gp.PermissionEntityId = 1 AND gp.PermissionAccessId = pa.AccessId AND gp.IsActive = 1)
;

ALTER TABLE BOLDRS_ScheduleLog ADD COLUMN ExportExecutionInfo text NULL;
CREATE TABLE BOLDRS_ActiveViewerSessions(
    Id SERIAL primary key NOT NULL,
    SiteId uuid NOT NULL,
    UserID int NOT NULL,
    ReportID uuid NOT NULL,
    ViewerToken varchar(255) NULL,
    ModifiedDateTimeUtc timestamp NOT NULL,
    ExpireDateTimeUtc timestamp NOT NULL)
;
CREATE INDEX IX_BOLDRS_ActiveViewerSessions_ViewerToken ON BOLDRS_ActiveViewerSessions (ViewerToken);
CREATE INDEX IX_BOLDRS_ActiveViewerSessions_ExpireDateTimeUtc ON BOLDRS_ActiveViewerSessions (ExpireDateTimeUtc);