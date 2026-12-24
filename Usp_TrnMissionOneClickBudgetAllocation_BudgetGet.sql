USE [SchoolEducationPortal3.0_PS_11_09_26]
GO
/****** Object:  StoredProcedure [dbo].[Usp_TrnMissionOneClickBudgetAllocation_BudgetGet]    Script Date: 22-12-2026 17:51:27 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
ALTER  PROCEDURE  [dbo].[Usp_TrnMissionOneClickBudgetAllocation_BudgetGet]
@AcademicYearId INT ,
@SchemeTypeId INT ,
@SchemeId INT ,
@DistrictId INT ,
@OfficeTypeId INT,
@OfficeTypeLevelId INT
AS
BEGIN
-- SET ARITHABORT ON
SET NOCOUNT ON;
		DECLARE @SchemeCode varchar(50) = '';
		DECLARE @EligibleClasses VARCHAR(200) = '', @SchemeEligibleAmount DECIMAL(18,2) = 0, @TotalAllotedbudget DECIMAL(18,2) = 0, @EPaymentByOfficeTypeLevelId SMALLINT = 0; 
	-- =============== SPECIAL SCHEME ===============
	IF(@SchemeTypeId = 2) 
	BEGIN
	

		SELECT 
			@SchemeCode = SS.SpecialSchemeCode , 
			@EligibleClasses = SS.Classids, 
			@SchemeEligibleAmount = SS.Amount
		FROM MstSSSpecialScheme SS WHERE SS.SpecialSchemeId = @SchemeId

		--===========================================================================
		--========================== Uniform Distribution ===========================
		--===========================================================================


		-- ============= START FOR Uniform Scheme =============
		IF (@SchemeCode = 'Uniform')
		BEGIN
			-- ============= START For DPC User =============
			IF(@OfficeTypeId = 11 ) 
			BEGIN
				
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.DistrictId = @DistrictId
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;

				WITH StudentClassesEligible AS(
					SELECT EC.splitdata AS EligibleClassId FROM fnSplitString(@EligibleClasses) EC
				)

				SELECT 
					Count(DISTINCT UD.StudentSamagraId) AS TotalEligibleStudents,
					(Count(DISTINCT UD.StudentSamagraId) * @SchemeEligibleAmount) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST((Count(DISTINCT UD.StudentSamagraId) * @SchemeEligibleAmount) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					TrnSchemeUniformDistribution UD 
				INNER JOIN
					MstStudentPromotion MSP ON MSP.SamagraId = UD.StudentSamagraId  AND MSP.AcademicYear = UD.AcademicYear
				INNER JOIN 
					StudentClassesEligible CLASS ON UD.ClassId = CLASS.EligibleClassId
				INNER JOIN
					MstSchoolRegistration SR ON UD.SchoolUdiceCode = SR.UdiceCode
				WHERE 
					SR.DistrictId = @DistrictId
					--AND MSP.CurrentStatus = 1
					AND MSP.AcademicYear = @AcademicYearId
					AND MSP.SamagraId != '000000000'
					AND UD.BRCVerificationStatusId = 2
					AND SR.SpecialSchoolId not in (13,14)    -- Eklavya,Kanya Shiksha Parisar	
					AND SR.SchoolMgmtGroupId = 1 -- State Government
			END
			-- ============= END For DPC User =============

		END
		-- ============= End For Uniform Scheme =============

		-- ============= START FOR LAPTOP Scheme =============
		IF (@SchemeCode = 'Laptop')
		BEGIN
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;

				SELECT 
					Count(DISTINCT SS.rollno) AS TotalEligibleStudents,
					(Count(DISTINCT SS.rollno) * @SchemeEligibleAmount) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST((Count(DISTINCT SS.rollno) * @SchemeEligibleAmount) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					MstSpecialSchemeStudentData SS 
				INNER JOIN 
					MstYear MY ON SS.AcademicYear = MY.AcademicYear
				WHERE 
					 MY.YEARNO = @AcademicYearId
					 AND SS.IsActive = 1
					 AND SS.IsDisQualified = 0
					 AND SS.IsUpdated = 1
					 AND SS.SpecialSchemeId = @SchemeId
		END
		-- ============= End For LAPTOP Scheme =============

		--=====================================================================================================================================
		-- ============= Sanitary Hygiene Distribution Class 7th To 8th  || OR || Sanitary Hygiene Distribution Class 9th To 12th =============
		--=====================================================================================================================================

		ELSE IF (@SchemeCode = 'Sanitary7to8' OR @SchemeCode = 'Sanitary9to12') 
		BEGIN

			-- ============= START For DPI User =============
			IF(@OfficeTypeId = 4 ) 
			BEGIN
				
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;

			-- GET ALL ELIGIBLE CLASSES
				WITH StudentClassesEligible AS(
					SELECT EC.splitdata AS EligibleClassId FROM fnSplitString(@EligibleClasses) EC
				)

				SELECT 
					Count(MSP.StudentId) AS TotalEligibleStudents,
					(Count(MSP.StudentId) * @SchemeEligibleAmount) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST((Count(MSP.SamagraId) * @SchemeEligibleAmount) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					MstStudentPromotion MSP 
				INNER JOIN 
					RegStudent RS ON MSP.StudentId = RS.StudentId
				INNER JOIN 
					StudentClassesEligible CLASS  ON MSP.ClassId = CLASS.EligibleClassId
				INNER JOIN
					MstSchoolRegistration SR ON MSP.SchoolUDISECode = SR.UdiceCode
				WHERE 
					MSP.CurrentStatus = 1
					AND MSP.AcademicYear = @AcademicYearId
					AND MSP.SamagraId != '000000000'
					AND SR.SchoolMgmtGroupId = 1  --== STATE GOVERNMENT SCHOOL
					AND RS.GenderId = 2 --== Girls Students Only
			END
			-- ============= END For DPI User =============

		END
		-- ============= END For - Sanitary Hygiene Distribution Class 7th To 8th  || OR ||  Sanitary Hygiene Distribution Class 9th To 12th =============
	
	
		--===========================================================================
		--==========================  SSA HOSTEL ADMIN (CPI) ========================
		--===========================================================================


		-- ============= START FOR Hostel KGBV - IV Scheme =============
		ELSE IF (@SchemeCode = 'Hostel')
		BEGIN
			-- ============= START For SSA HOSTEL ADMIN (CPI) User =============
			IF(@OfficeTypeId = 4 ) 
			BEGIN
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					--AND BUDGET.DistrictId = @DistrictId
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;

				SELECT 
					Count(DISTINCT hstd.SamagraId) AS TotalEligibleStudents,
					(Count(DISTINCT hstd.SamagraId) * @SchemeEligibleAmount) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST((Count(DISTINCT hstd.SamagraId) * @SchemeEligibleAmount) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					--TrnHostelSchemeDistribution HSD 
					RegHostelStudent hstd 
				INNER JOIN
					MstRegHostel  hr  on hr.HostelId = hstd.hostelId
				WHERE  
					hstd.IsActive =1 
					and hstd.IsRegister =1 
					and hstd.IsLocked=1
					and hstd.AcademicYear = @AcademicYearId
					and cast(ISNULL(hstd.SamagraId, 0) AS INT )!= 0
					and	hr. HostelSubTypeCode = 1
					and hr.HostelTypeCode = 4

			END
			-- ============= END  For SSA HOSTEL ADMIN (CPI) User =============

		END
		-- ============= End For  Hostel KGBV - IV Scheme =============


		--===========================================================================
		--==========================  CWSN SCHEME DISTRIBUTION 9 TO 12 ========================
		--===========================================================================


		-- ============= START FOR CWSN SCHEME DISTRIBUTION 9 TO 12 Scheme =============
		ELSE IF (@SchemeCode = 'CWSN9TO12')
		BEGIN
			-- ============= START For CWSN DISTRICT LEVEL (DEO / DPC as per mapping) User: OfficeTypeLevelId = 3 =============
			IF(@OfficeTypeLevelId = 3)
			BEGIN
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.DistrictId = @DistrictId  -- District filter
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;
				SELECT 
					Count(CWSN.StudentSamagraId) AS TotalEligibleStudents,
					SUM(CWSN.TransportationAllowance + CWSN.BrailleStationeryMaterialAllowance
					+ CWSN.EscortAllowance + CWSN.ReaderAllowance + CWSN.StipendAllowance) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST( SUM(CWSN.TransportationAllowance + CWSN.BrailleStationeryMaterialAllowance
					+ CWSN.EscortAllowance + CWSN.ReaderAllowance + CWSN.StipendAllowance) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					TrnSchemeCWSNDistribution CWSN
					INNER JOIN MstSchoolRegistration SRD ON SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId  -- District filter
				WHERE  
					CWSN.IsActive =1 
					AND CWSN.SanctionStatus = 2
					AND CWSN.VerificationStatusId = 2
					and CWSN.AcademicYear = @AcademicYearId
					and cast(ISNULL(CWSN.StudentSamagraId, 0) AS INT )!= 0
					AND CWSN.ClassId BETWEEN 9 AND 12
					AND CWSN.CertificateIssueAuthorityID = 1
					AND (CWSN.TransportationAllowance + 
						 CWSN.BrailleStationeryMaterialAllowance +
						 CWSN.EscortAllowance +
						 CWSN.ReaderAllowance + 
						 CWSN.StipendAllowance) != 0 
			END
			-- ============= END For CWSN DISTRICT LEVEL (DEO / DPC as per mapping) User =============
			-- ============= START For CWSN STATE (HO / CPI) User =============
			ELSE IF(@OfficeTypeLevelId = 1)  -- HO / State level (Kapil, 2026-12)
			BEGIN
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET  
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;
				SELECT 
					Count(CWSN.StudentSamagraId) AS TotalEligibleStudents,
					SUM(CWSN.TransportationAllowance + CWSN.BrailleStationeryMaterialAllowance
					+ CWSN.EscortAllowance + CWSN.ReaderAllowance + CWSN.StipendAllowance) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST( SUM(CWSN.TransportationAllowance + CWSN.BrailleStationeryMaterialAllowance
					+ CWSN.EscortAllowance + CWSN.ReaderAllowance + CWSN.StipendAllowance) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					TrnSchemeCWSNDistribution CWSN 
				WHERE  
					CWSN.IsActive =1 
					AND CWSN.SanctionStatus = 2
					AND CWSN.VerificationStatusId = 2
					and CWSN.AcademicYear = @AcademicYearId
					and cast(ISNULL(CWSN.StudentSamagraId, 0) AS INT )!= 0
					AND CWSN.ClassId BETWEEN 9 AND 12
					AND CWSN.CertificateIssueAuthorityID = 1
					AND (CWSN.TransportationAllowance + 
						 CWSN.BrailleStationeryMaterialAllowance +
						 CWSN.EscortAllowance +
						 CWSN.ReaderAllowance + 
						 CWSN.StipendAllowance) != 0 
			END
			-- ============= END For CWSN STATE (HO / CPI) User =============
		END
		-- ============= End FOR CWSN SCHEME DISTRIBUTION 9 TO 12 Scheme =============
		-- ============= START FOR CWSN SCHEME DISTRIBUTION 1 TO 8 Scheme =============
		ELSE IF (@SchemeCode = 'CWSN1TO8')
		BEGIN
			-- ============= START For CWSN DISTRICT LEVEL (DEO / DPC as per mapping) User: OfficeTypeLevelId = 3 =============
			IF(@OfficeTypeLevelId = 3)
			BEGIN
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.DistrictId = @DistrictId  -- District filter
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;
				SELECT 
					Count(CWSN.StudentSamagraId) AS TotalEligibleStudents,
					SUM(CWSN.TransportationAllowance + CWSN.EscortAllowance +
					CWSN.ReaderAllowance + CWSN.StipendAllowance) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST( SUM(CWSN.TransportationAllowance + CWSN.EscortAllowance + 
					CWSN.ReaderAllowance + CWSN.StipendAllowance) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					TrnSchemeCWSNDistribution CWSN
					INNER JOIN MstSchoolRegistration SRD ON SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId  -- District filter
				WHERE  
					CWSN.IsActive =1 
					AND CWSN.SanctionStatus = 2
					AND CWSN.VerificationStatusId = 2
					and CWSN.AcademicYear = @AcademicYearId
					and cast(ISNULL(CWSN.StudentSamagraId, 0) AS INT )!= 0
					AND CWSN.ClassId BETWEEN 1 AND 8
					AND CWSN.CertificateIssueAuthorityID = 1
					AND (CWSN.TransportationAllowance + 
						 CWSN.EscortAllowance +
						 CWSN.ReaderAllowance + 
						 CWSN.StipendAllowance) != 0 
			END
			-- ============= END For CWSN DISTRICT LEVEL (DEO / DPC as per mapping) User =============
			-- ============= START For CWSN STATE (HO / CPI) User =============
			ELSE IF(@OfficeTypeLevelId = 1)  -- HO / State level (Kapil, 2026-12)
			BEGIN
				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.OfficeTypeId = @OfficeTypeId
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;
				SELECT 
					Count(CWSN.StudentSamagraId) AS TotalEligibleStudents,
					SUM(CWSN.TransportationAllowance + CWSN.EscortAllowance +
					CWSN.ReaderAllowance + CWSN.StipendAllowance) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST( SUM(CWSN.TransportationAllowance + CWSN.EscortAllowance + 
					CWSN.ReaderAllowance + CWSN.StipendAllowance) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					TrnSchemeCWSNDistribution CWSN 
				WHERE  
					CWSN.IsActive =1 
					AND CWSN.SanctionStatus = 2
					AND CWSN.VerificationStatusId = 2
					and CWSN.AcademicYear = @AcademicYearId
					and cast(ISNULL(CWSN.StudentSamagraId, 0) AS INT )!= 0
					AND CWSN.ClassId BETWEEN 1 AND 8
					AND CWSN.CertificateIssueAuthorityID = 1
					AND (CWSN.TransportationAllowance + 
						 CWSN.EscortAllowance +
						 CWSN.ReaderAllowance + 
						 CWSN.StipendAllowance) != 0 
			END
			-- ============= END For CWSN STATE (HO / CPI) User =============
		END
		-- ============= End FOR CWSN SCHEME DISTRIBUTION 1 TO 8 Scheme =============
			-- ============= START FOR Apj Kalam Scheme =============
		IF (@SchemeCode = 'ApjKalam')
		BEGIN
				SELECT 
					@TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) 
				FROM TrnMissionOneClickBudgetAllocation BUDGET 
				WHERE 
					BUDGET.BudgetRequestStatus in(1,2) 
					AND BUDGET.IsActive = 1
					AND BUDGET.SchemeTypeId = @SchemeTypeId
					AND BUDGET.SchemeId = @SchemeId
					AND BUDGET.AcademicYearId = @AcademicYearId;

				SELECT 
					Count(DISTINCT APJ.StudentSamagraId) AS TotalEligibleStudents,
					(Count(DISTINCT APJ.StudentSamagraId) * @SchemeEligibleAmount) AS TotalBudgetAsPerEligiblity,
					@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					CAST((Count(DISTINCT APJ.StudentSamagraId) * @SchemeEligibleAmount) - @TotalAllotedbudget AS decimal) AS TotalBudgetToBeRequired
				FROM 
					TrnSchemeApjAbdulKalam APJ 
				WHERE 
					 APJ.AcademicYearid = @AcademicYearId
					AND CAST(APJ.StudentSamagraId AS bigint) != 0
					AND APJ.StatusId IN (1,2)  -- PENDING/VERIFIED

		END
		-- ============= End For Uniform Scheme =============

	END 
	ELSE 
		-- =============== DEPARTMENTAL SCHEME ===============
	IF(@SchemeTypeId = 1) 
	BEGIN
		--===========================================================================
		--==========================  ALL DEPARTMENTAL SCHEME ========================
		--===========================================================================
			SELECT
				@EPaymentByOfficeTypeLevelId = EPaymentByOfficeTypeLevelId
			FROM MstScheme SS   
			INNER JOIN MstYear MY  ON SS.AcademicYear = MY.AcademicYear
			WHERE SS.SchemeId = @SchemeId AND MY.YearNo = @AcademicYearId

			IF(@EPaymentByOfficeTypeLevelId = 1) -- STATE LEVEL
			BEGIN

				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
					WHERE 
						BUDGET.BudgetRequestStatus in(1,2) 
						AND BUDGET.IsActive = 1
						AND BUDGET.OfficeTypeId = @OfficeTypeId
						AND BUDGET.SchemeTypeId = @SchemeTypeId
						AND BUDGET.SchemeId = @SchemeId
						AND BUDGET.AcademicYearId = @AcademicYearId;

					SELECT 
						Count(DepScheme.StudentId) AS TotalEligibleStudents,
						ISNULL(SUM(DepScheme.Amount),0) AS TotalBudgetAsPerEligiblity,
						@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
						CAST(ISNULL(SUM(DepScheme.Amount),0) - @TotalAllotedbudget AS decimal(18,2)) AS TotalBudgetToBeRequired
					FROM 
						TrnSchemeSanctionStatus DepScheme
					INNER JOIN 
						MstScheme MS ON MS.SchemeCode = DepScheme.SchemeCode AND MS.SchemeId = DepScheme.SchemeId
					INNER JOIN 
						MstYear MY ON MS.AcademicYear = MY.AcademicYear
					WHERE 
						CAST(DepScheme.SamagraId AS bigint )!= 0
						AND DepScheme.SchemeId = @SchemeId
						AND MY.YearNo = @AcademicYearId
			END
			ELSE IF(@EPaymentByOfficeTypeLevelId = 3) -- DISTRICT LEVEL
			BEGIN

				SELECT @TotalAllotedbudget = ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET 
					WHERE 
						BUDGET.BudgetRequestStatus in (1,2) 
						AND BUDGET.IsActive = 1
						AND BUDGET.OfficeTypeId = @OfficeTypeId
						AND BUDGET.SchemeTypeId = @SchemeTypeId
						AND BUDGET.SchemeId = @SchemeId
						AND BUDGET.DistrictId = @DistrictId
						AND BUDGET.AcademicYearId = @AcademicYearId;

					-- SELECT 
					-- 	Count(DepScheme.StudentId) AS TotalEligibleStudents,
					-- 	ISNULL(SUM(DepScheme.Amount),0) AS TotalBudgetAsPerEligiblity,
					-- 	@TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
					-- 	CAST(ISNULL(SUM(DepScheme.Amount),0) - @TotalAllotedbudget AS decimal(18,2)) AS TotalBudgetToBeRequired
					-- FROM 
					-- 	TrnSchemeSanctionStatus DepScheme
					-- INNER JOIN 
					-- 	MstScheme MS ON MS.SchemeCode = DepScheme.SchemeCode AND MS.SchemeId = DepScheme.SchemeId
					-- INNER JOIN 
					-- 	MstStudentPromotion MSP (nolock) ON DepScheme.AcademicYearId = MSP.AcademicYear AND DepScheme.StudentId = MSP.StudentId AND MSP.CurrentStatus = 1
					-- INNER JOIN 
					-- 	MstSchoolRegistration SR ON MSP.SchoolUDISECode =  SR.UdiceCode AND SR.IsActive = 1 AND SR.DistrictId = @DistrictId
					-- INNER JOIN 
					-- 	MstYear MY ON MS.AcademicYear = MY.AcademicYear
					-- WHERE 
					-- 	CAST(DepScheme.SamagraId AS bigint )!= 0
					-- 	AND DepScheme.SchemeId = @SchemeId
					-- 	AND MY.YearNo = @AcademicYearId
					-- 	AND SR.DistrictId = @DistrictId
          SELECT
            COUNT(DepScheme.StudentId) AS TotalEligibleStudents,
            SUM(DepScheme.Amount) AS TotalBudgetAsPerEligiblity,
            @TotalAllotedbudget AS TotalBudgetAlreadyAlloted,
            SUM(DepScheme.Amount) - @TotalAllotedbudget AS TotalBudgetToBeRequired
          FROM
            TrnSchemeSanctionStatus DepScheme
            INNER JOIN MstScheme MS ON MS.SchemeId = DepScheme.SchemeId
            INNER JOIN MstStudentPromotion MSP ON DepScheme.AcademicYearId = MSP.AcademicYear
            INNER JOIN MstSchoolRegistration SR ON MSP.SchoolUDISECode = SR.UdiceCode
            INNER JOIN MstYear MY ON MS.AcademicYear = MY.AcademicYear
          WHERE
            CAST(DepScheme.SamagraId AS bigint) != 0
            AND DepScheme.SchemeId = @SchemeId
            AND MY.YearNo = @AcademicYearId
            AND SR.DistrictId = @DistrictId
            AND SR.IsActive = 1
            AND DepScheme.StudentId = MSP.StudentId
			END
			
	END 
SET NOCOUNT OFF;
-- SET ARITHABORT OFF;
END
--================================