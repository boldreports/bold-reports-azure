INSERT into [BOLDRS_ExportType] (Name,IsActive) VALUES (N'Text', 1)
;
ALTER TABLE [BOLDRS_ScheduleDetail] ADD [ExportSetup] [nvarchar](4000) NULL;
;

CREATE TABLE [BOLDRS_UserDefaultCategory](
	[Id] [uniqueidentifier] PRIMARY KEY NOT NULL,
	[SiteId] [uniqueidentifier] NOT NULL,
	[UserId] [int] NOT NULL,
	[Name] [nvarchar](255) NOT NULL,
	[Description] [nvarchar](1026) NULL,
	[IsDefaultCategory] [bit] NOT NULL DEFAULT 1,
	[IsActive] [bit] NOT NULL,
	[CreatedById] [int] NOT NULL,
	[CreatedDate] [datetime] NOT NULL,
	[ModifiedById] [int] NOT NULL,
	[ModifiedDate] [datetime] NOT NULL)
;

ALTER TABLE [BOLDRS_UserDefaultCategory] ADD CONSTRAINT [FK_UserDefaultCategory_UserId] FOREIGN KEY([UserId]) REFERENCES [BOLDRS_User] ([Id]) ON DELETE CASCADE
;

CREATE UNIQUE NONCLUSTERED INDEX [IX_BOLDRS_UserDefaultCategory_UserId] ON [BOLDRS_UserDefaultCategory] ([UserId], [IsDefaultCategory])
;

DECLARE @ItemParentFk nvarchar(256) = (SELECT [name] FROM sys.foreign_keys WHERE [parent_object_id] = OBJECT_ID(N'BOLDRS_Item') AND [referenced_object_id] = OBJECT_ID(N'BOLDRS_Item'))
IF @ItemParentFk IS NOT NULL
	EXEC(N'ALTER TABLE [BOLDRS_Item] DROP CONSTRAINT [' + @ItemParentFk + N']')
;

CREATE TABLE [BOLDRS_ItemProcessingStatus](
	[Id] [int] IDENTITY(1,1) primary key NOT NULL,
	[ItemLogTypeId] [int] NOT NULL,
	[ItemId] [uniqueidentifier] NOT NULL,
	[ViewerId] [uniqueidentifier] NOT NULL,
	[ModifiedDate] [datetime] NOT NULL,
	[IsActive] [bit] NOT NULL,
	[ScriptLoadingTime] [bigint] NULL,
	[ScriptProcessingTime] [bigint] NULL,
	[ReportDownloadTime] [bigint] NULL,
	[ParseTime] [bigint] NULL,
	[EvaluateTime] [bigint] NULL,
	[LayoutTime] [bigint] NULL,
	[JsonPrepareTime] [bigint] NULL,
	[InternalProcessingTime] [bigint] NULL,
	[HTTPRequestTime] [bigint] NULL,
	[RenderTime] [bigint] NULL,
	[ReportLoadTime] [bigint] NULL,
	[TotalReportProcessingTime] [bigint] NULL,
	[TotalDataRetrievalTime] [bigint] NULL,
	[ReportPreviewStartTime] [datetime] NULL,
	[ReportPreviewEndTime] [datetime] NULL,
	[UserId] [int] NOT NULL,
	[TenantIdentifier] [nvarchar](255) NOT NULL)
;

CREATE TABLE [BOLDRS_ReportExportMetrics](
	[Id] [int] IDENTITY(1,1) primary key NOT NULL,
	[ItemId] [uniqueidentifier] NOT NULL,
	[UserId] [int] NOT NULL,
	[TenantIdentifier] [nvarchar](255) NOT NULL,
	[ExportId] [uniqueidentifier] NOT NULL,
	[ExportType] [nvarchar](255) NOT NULL,
	[ExportQueuedTime] [datetime] NULL,
	[ExportWaitingTimeInQueue] [decimal](18,6) NULL,
	[ExportStartTime] [datetime] NULL,
	[ExportEndTime] [datetime] NULL,
	[ExportProcessingTime] [decimal](18,6) NULL,
	[ExportStatus] [nvarchar](255) NULL,
	[TotalExportTime] [decimal](18,6) NULL,
	[ExportFormat] [nvarchar](255) NULL,
	[ModifiedDate] [datetime] NOT NULL,
	[IsActive] [bit] NOT NULL)
;


ALTER TABLE [BOLDRS_ReportCopyLog] ADD [MappingDetails] NVARCHAR(MAX) NULL;

CREATE TABLE [BOLDRS_ScheduleAttributes](
    [Id] [int] IDENTITY(1,1) PRIMARY KEY NOT NULL,
    [ScheduleId] [uniqueidentifier] NOT NULL,
    [CustomAttributes] [nvarchar](max) NOT NULL,
    [IsActive] [bit] NOT NULL)
;

ALTER TABLE [BOLDRS_ScheduleAttributes] ADD FOREIGN KEY([ScheduleId]) REFERENCES [BOLDRS_Item] ([Id])
;

-- Widen RecurrenceInfo so a monthly schedule carrying a list of specific
-- dates/months (or a long relative weekday list) fits in the column.
ALTER TABLE [BOLDRS_ScheduleDetail] ALTER COLUMN [RecurrenceInfo] NVARCHAR(MAX) NULL;

-- Add the new Report level 'Publish' permission access and map it to the report permission entities.
IF NOT EXISTS (SELECT 1 FROM [BOLDRS_PermissionAccess] WHERE [AccessId] = 32)
    INSERT INTO [BOLDRS_PermissionAccess] (Name, AccessId, IsActive) VALUES (N'Publish',32,1)
;
INSERT INTO [BOLDRS_PermissionAccEntity] (PermissionEntityId, PermissionAccessId, IsActive) SELECT 1, pa.[Id], 1 FROM [BOLDRS_PermissionAccess] pa WHERE pa.[AccessId] = 32 AND NOT EXISTS (SELECT 1 FROM [BOLDRS_PermissionAccEntity] WHERE [PermissionEntityId] = 1 AND [PermissionAccessId] = pa.[Id])
;
INSERT INTO [BOLDRS_PermissionAccEntity] (PermissionEntityId, PermissionAccessId, IsActive) SELECT 2, pa.[Id], 1 FROM [BOLDRS_PermissionAccess] pa WHERE pa.[AccessId] = 32 AND NOT EXISTS (SELECT 1 FROM [BOLDRS_PermissionAccEntity] WHERE [PermissionEntityId] = 2 AND [PermissionAccessId] = pa.[Id])
;
INSERT INTO [BOLDRS_PermissionAccEntity] (PermissionEntityId, PermissionAccessId, IsActive) SELECT 3, pa.[Id], 1 FROM [BOLDRS_PermissionAccess] pa WHERE pa.[AccessId] = 32 AND NOT EXISTS (SELECT 1 FROM [BOLDRS_PermissionAccEntity] WHERE [PermissionEntityId] = 3 AND [PermissionAccessId] = pa.[Id])
;
-- Grant the System Administrator group full Publish access on all reports.
INSERT INTO [BOLDRS_GroupPermission] ([PermissionAccessId],[PermissionEntityId],[ItemId],[SettingsTypeId],[ItemTypeId],[ScopeGroupId],[GroupId],[IsActive]) SELECT pa.[AccessId], 1, NULL, NULL, NULL, NULL, g.[Id], 1 FROM [BOLDRS_PermissionAccess] pa CROSS JOIN [BOLDRS_Group] g WHERE pa.[AccessId] = 32 AND g.[Name] = N'System Administrator' AND NOT EXISTS (SELECT 1 FROM [BOLDRS_GroupPermission] gp WHERE gp.[GroupId] = g.[Id] AND gp.[PermissionEntityId] = 1 AND gp.[PermissionAccessId] = pa.[AccessId] AND gp.[IsActive] = 1)
;

ALTER TABLE [BOLDRS_ScheduleLog] ADD [ExportExecutionInfo] NVARCHAR(max) NULL;
;
CREATE TABLE [BOLDRS_ActiveViewerSessions](
	[Id] [int] IDENTITY(1,1) primary key NOT NULL,
	[SiteId] [uniqueidentifier] NOT NULL,
	[UserID] [int] NOT NULL,
	[ReportID] [uniqueidentifier] NOT NULL,
	[ViewerToken] [nvarchar](255) NULL,
	[ModifiedDateTimeUtc] [datetime] NOT NULL,
	[ExpireDateTimeUtc] [datetime] NOT NULL)
;

CREATE INDEX [IX_BOLDRS_ActiveViewerSessions_ViewerToken] ON [BOLDRS_ActiveViewerSessions]([ViewerToken])
;
CREATE INDEX [IX_BOLDRS_ActiveViewerSessions_ExpireDateTimeUtc] ON [BOLDRS_ActiveViewerSessions]([ExpireDateTimeUtc])
;