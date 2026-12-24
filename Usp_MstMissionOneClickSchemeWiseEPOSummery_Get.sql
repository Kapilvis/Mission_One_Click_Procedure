USE [SchoolEducationPortal3.0_PS_11_09_26]
GO
/****** Object:  StoredProcedure [dbo].[Usp_MstMissionOneClickSchemeWiseEPOSummery_Get]    Script Date: 22-12-2026 17:38:16 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

ALTER Procedure  [dbo].[Usp_MstMissionOneClickSchemeWiseEPOSummery_Get]
@AcademicYear INT,
@SchemeTypeId INT,
@SchemeId INT,
@GeneratedByOffice VARCHAR(15),
@DistrictId INT ,
@OfficeTypeId INT,
@OfficeTypeLevelId INT  -- CWSN district level: 3 = District, else HO
AS
BEGIN
SET nocount ON;
SET ARITHABORT ON;
	DECLARE @SchemeCode VARCHAR(50) = '', @SchemEligiblityAmount decimal(18,2) = 0, @SchemeName VARCHAR(200) = '' ,@EligibleClasses VARCHAR(200) = '';
	DECLARE @AvailableBudget DECIMAL(18,2) = 0, @TotalBudget DECIMAL(18,2) = 0, @ProcessedBudget DECIMAL(18,2) = 0, @EPaymentByOfficeTypeLevelId smallint = 0;

	-- =============== SPECIAL SCHEME ===============
		IF(@SchemeTypeId = 2)
		BEGIN
			-- SET SCHEME DETAILS
			SELECT
				@SchemeCode = SS.SpecialSchemeCode,
				@SchemeName = SS.SpecialSchemeEng,
				@SchemEligiblityAmount = SS.Amount,
				@EligibleClasses = SS.Classids
			FROM MstSSSpecialScheme SS  WITH(NOLOCK) 
			INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
			WHERE SS.SpecialSchemeId = @SchemeId AND MY.YearNo = @AcademicYear

		--===========================================================================
		--====================== Uniform Distribution Scheme ========================
		--===========================================================================

		IF (@SchemeCode = 'Uniform')
			BEGIN
			
			-- CALCULATE AVAILABLE BUDGET FOR SCHEME
			SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
										WHERE BUDGET.BudgetRequestStatus = 2  
										AND BUDGET.IsActive = 1
										AND BUDGET.DistrictId = @DistrictId
										AND BUDGET.OfficeTypeId = @OfficeTypeId
										AND BUDGET.SchemeTypeId = @SchemeTypeId
										AND BUDGET.SchemeId = @SchemeId
										AND BUDGET.AcademicYearId = @AcademicYear
								),0)
			SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
						WHERE BUD.SchemeTypeId = @SchemeTypeId
							AND BUD.SchemeId = @SchemeId
							AND BUD.AcademicYear = @AcademicYear
							AND BUD.BaneficiaryCurrentStatus = 1
							AND BUD.BaneficiaryIsDeleted = 0
							AND BUD.BaneficiaryIsActive = 1
							AND BUD.ePaymentReprocessOrderNo = 0
							AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
								),0)
			SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

			WITH StudentClassesEligible AS(
				SELECT EC.splitdata AS EligibleClassId FROM fnSplitString(@EligibleClasses) EC
			),
			TblLikelyEligibleStudents AS(
			SELECT 
					SchemeCode,
					SchemeId,
					DistrictId, 
					COUNT(SamagraId) AS TotalEligibleStudents
			FROM (
				SELECT
					@SchemeCode AS SchemeCode,
					@SchemeId AS SchemeId,
					SR.DistrictId, 
					MSP.SamagraId
				FROM 
					MstStudentPromotion MSP WITH(NOLOCK)
				INNER JOIN 
					StudentClassesEligible CLASS WITH(NOLOCK) ON MSP.ClassId = CLASS.EligibleClassId
				INNER JOIN
					MstSchoolRegistration SR  WITH (NOLOCK) ON MSP.SchoolUDISECode = SR.UdiceCode
				LEFT JOIN TrnSchemeUniformDistribution UD WITH (NOLOCK)
					ON MSP.SamagraId = UD.StudentSamagraId
					AND MSP.AcademicYear = UD.AcademicYear	
					and UD.isactive=1
				WHERE
					MSP.AcademicYear = @AcademicYear
					AND MSP.CurrentStatus= 1
					AND CAST(MSP.SamagraId AS bigint) != 0
					AND SR.DistrictId = @DistrictId
					AND SR.SpecialSchoolId not in (13,14)   -- Eklavya,Kanya Shiksha Parisar	
					AND SR.SchoolMgmtGroupId = 1 -- State Government
				    --AND SR.UdiceCode NOT IN (SELECT SchoolUdiseCode FROM TrnSchemeUniformDistributionNotEligibleSchools)
					AND UD.StudentSamagraId IS NULL
			UNION 
			SELECT
					@SchemeCode AS SchemeCode,
					@SchemeId AS SchemeId,
					SR.DistrictId, 
					UD.StudentSamagraId AS SamagraId
				FROM 
					TrnSchemeUniformDistribution UD WITH(NOLOCK)
				INNER JOIN 
					StudentClassesEligible CLASS WITH(NOLOCK) ON UD.ClassId = CLASS.EligibleClassId
				INNER JOIN
					MstSchoolRegistration SR  WITH (NOLOCK) ON UD.SchoolUDICECode = SR.UdiceCode
				WHERE
					UD.AcademicYear = @AcademicYear
				--	AND UD.BRCVerificationStatusId != 3
					AND CAST(UD.StudentSamagraId AS bigint) != 0
					AND SR.DistrictId = @DistrictId
					AND SR.SpecialSchoolId not in (13,14) -- Eklavya,Kanya Shiksha Parisar	
					AND SR.SchoolMgmtGroupId = 1 -- State Government
				    --AND SR.UdiceCode NOT IN (SELECT SchoolUdiseCode FROM TrnSchemeUniformDistributionNotEligibleSchools)
				) AS EligibleStudents
				GROUP BY  
				SchemeCode,
					SchemeId,
					DistrictId
			),
			tblStudentCount AS (
				SELECT
					LSTD.SchemeCode,
					LSTD.TotalEligibleStudents,
					COUNT(UD.BRCVerificationStatusId) AS TotalVerifiedStudents,
					SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
					SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents
				FROM 
					TrnSchemeUniformDistribution UD WITH (NOLOCK) 
				INNER JOIN
					MstSchoolRegistration SR  WITH (NOLOCK) ON UD.SchoolUDICECode = SR.UdiceCode
				INNER JOIN 
					StudentClassesEligible CLASS WITH(NOLOCK) ON UD.ClassId = CLASS.EligibleClassId
				LEFT JOIN 
					TblLikelyEligibleStudents LSTD WITH (NOLOCK) ON UD.SchemeId = LSTD.SchemeId
				LEFT JOIN 
					TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON UD.StudentSamagraId = PP.BeneficiaryId 
						AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
						AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
						AND PP.ePaymentReprocessOrderNo = 0
						AND PP.BaneficiaryIsDeleted = 0
				WHERE				
					UD.BRCVerificationStatusId = 2
					AND UD.AcademicYear = @AcademicYear
					AND CAST(UD.StudentSamagraId AS bigint) != 0
					AND SR.DistrictId = @DistrictId
					AND SR.SpecialSchoolId not in (13,14)   -- Eklavya,Kanya Shiksha Parisar	
					AND SR.SchoolMgmtGroupId = 1 -- State Government
				   -- AND SR.UdiceCode NOT IN (SELECT SchoolUdiseCode FROM TrnSchemeUniformDistributionNotEligibleSchools)
				GROUP BY LSTD.SchemeCode,
						LSTD.TotalEligibleStudents
			)

			SELECT
				SS.SpecialSchemeEng as SchemeName,
				SS.SpecialSchemeCode as SchemeCode,
				CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
				CAST((STD.TotalEligibleStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
				CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
				CAST((STD.TotalVerifiedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
				CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
				CAST((STD.TotalProcessedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
				CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
				CAST((STD.TotalPendingStudents * @SchemEligiblityAmount)  AS decimal(18,2)) AS TotalPendingStudentsAmount,
				@AvailableBudget AS TotalAvailableBudget,
				@TotalBudget AS TotalSanctionedBudget
			FROM tblStudentCount STD
			INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
			INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear
		END
		
		--===========================================================================
		--====================== Laptop Distribution Scheme ========================
		--===========================================================================

		ELSE IF (@SchemeCode = 'Laptop')
			BEGIN
			
			-- CALCULATE AVAILABLE BUDGET FOR SCHEME
			SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
										WHERE BUDGET.BudgetRequestStatus = 2  
										AND BUDGET.IsActive = 1
										AND BUDGET.OfficeTypeId = @OfficeTypeId
										AND BUDGET.SchemeTypeId = @SchemeTypeId
										AND BUDGET.SchemeId = @SchemeId
										AND BUDGET.AcademicYearId = @AcademicYear
								),0)
			SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
						WHERE BUD.SchemeTypeId = @SchemeTypeId
							AND BUD.SchemeId = @SchemeId
							AND BUD.AcademicYear = @AcademicYear
							AND BUD.BaneficiaryCurrentStatus = 1
							AND BUD.BaneficiaryIsDeleted = 0
							AND BUD.BaneficiaryIsActive = 1
							AND BUD.ePaymentReprocessOrderNo = 0
							AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
								),0)
			SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

			
				WITH tblStudentCount AS (
					SELECT
						@SchemeCode AS SchemeCode,
						COUNT(ss.rollno) as TotalEligibleStudents,
						SUM(CASE WHEN ss.IsUpdated = 1 AND SS.IsDisQualified = 0 THEN 1 ELSE 0 END) AS TotalVerifiedStudents,
						SUM(CASE WHEN ss.IsUpdated = 1 AND SS.IsDisQualified = 0 AND PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE WHEN ss.IsUpdated = 1 AND SS.IsDisQualified = 0 AND PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents
					 FROM  MstSpecialSchemeStudentData  ss with (nolock) 
					 INNER JOIN MSTYEAR  MY on SS.AcademicYear = MY.AcademicYear
					 LEFT JOIN 
							TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON SS.rollno = PP.BeneficiaryId 
								AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
								AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
								AND PP.ePaymentReprocessOrderNo = 0
								AND PP.BaneficiaryIsDeleted = 0
					 where 
						ss.SpecialSchemeId = @SchemeId
						and MY.YearNo = @AcademicYear
						and ss.IsActive = 1
						
				)

			SELECT
				SS.SpecialSchemeEng as SchemeName,
				SS.SpecialSchemeCode as SchemeCode,
				CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
				CAST((STD.TotalEligibleStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
				CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
				CAST((STD.TotalVerifiedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
				CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
				CAST((STD.TotalProcessedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
				CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
				CAST((STD.TotalPendingStudents * @SchemEligiblityAmount)  AS decimal(18,2)) AS TotalPendingStudentsAmount,
				@AvailableBudget AS TotalAvailableBudget,
				@TotalBudget AS TotalSanctionedBudget
			FROM tblStudentCount STD
			INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
			INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear
		END
		--=====================================================================================================================================
		-- ============= Sanitary Hygiene Distribution Class 7th To 8th  || OR || Sanitary Hygiene Distribution Class 9th To 12th =============
		--=====================================================================================================================================
		ELSE IF (@SchemeCode = 'Sanitary7to8' OR @SchemeCode = 'Sanitary9to12') 
		BEGIN
	
		-- CALCULATE AVAILABLE BUDGET FOR SCHEME
				SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
											WHERE BUDGET.BudgetRequestStatus = 2  
											AND BUDGET.IsActive = 1
											AND BUDGET.OfficeTypeId = @OfficeTypeId
											AND BUDGET.SchemeTypeId = @SchemeTypeId
											AND BUDGET.SchemeId = @SchemeId
											AND BUDGET.AcademicYearId = @AcademicYear
									),0)
				SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
							WHERE BUD.SchemeTypeId = @SchemeTypeId
								AND BUD.SchemeId = @SchemeId
								AND BUD.AcademicYear = @AcademicYear
								AND BUD.BaneficiaryCurrentStatus = 1
								AND BUD.BaneficiaryIsDeleted = 0
								AND BUD.BaneficiaryIsActive = 1
								AND BUD.ePaymentReprocessOrderNo = 0
								AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
									),0)
				SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				WITH StudentClassesEligible AS(
					SELECT EC.splitdata AS EligibleClassId FROM fnSplitString(@EligibleClasses) EC
				),
				tblLikelyEligibleStudents AS(
					SELECT 
						RS.SamagraId
					FROM RegStudent RS WITH(NOLOCK)
					INNER JOIN MstStudentPromotion MSP WITH(NOLOCK) ON MSP.StudentId = RS.StudentId AND MSP.AcademicYear = @AcademicYear
					INNER JOIN StudentClassesEligible CLS WITH(NOLOCK) ON MSP.ClassId = CLS.EligibleClassId
					WHERE  MSP.CurrentStatus = 1 
					AND RS.GenderId = 2 
					AND CAST(MSP.SamagraId AS bigint) != 0
					AND NOT EXISTS (SELECT 1 FROM InvalidDataForSanitaryHygieneScheme INVALID WITH(NOLOCK) WHERE MSP.SamagraId = INVALID.StudentSamagraId )
					UNION
					SELECT 
					 SAN.StudentSamagraId AS SamagraId
					FROM TrnSchemeSanitaryHygieneDistribution  SAN WITH(NOLOCK)
					INNER JOIN StudentClassesEligible CLS WITH(NOLOCK) ON SAN.ClassId = CLS.EligibleClassId and SAN.AcademicYear = @AcademicYear 
					WHERE SAN.IsActive = 1
				),
				tblAccountUpdatedStudents AS(
					SELECT 
						RS.StudentId, 
						RS.StudentNameEng, 
						RS.GenderId,
						CAST (1 AS BIT ) AS IsAccountUpdated
					FROM RegStudent RS WITH(NOLOCK)
					WHERE 
						ISNULL(RS.AccountNo,'NA') != 'NA' 
						AND ISNULL(RS.IFSCCode,'NA')  != 'NA'
						AND ISNULL(RS.BankId,0) != 0
						AND GenderId = 2			
					UNION
					SELECT 
						RS.StudentId, 
						RS.StudentNameEng, 
						RS.GenderId,
						CAST (1 AS BIT ) AS IsAccountUpdated
					FROM TrnSchemeSanitaryHygieneDistribution  SAN WITH(NOLOCK) 
					INNER JOIN RegStudent RS WITH(NOLOCK) ON SAN.StudentSamagraId = RS.SamagraId 
					INNER JOIN StudentClassesEligible CLS WITH(NOLOCK) ON SAN.ClassId = CLS.EligibleClassId 
					WHERE SAN.IsActive = 1
					AND SAN.AcademicYear = @AcademicYear
					),
				tblStudentCount AS (
					SELECT
						@SchemeCode AS SchemeCode,
						COUNT(MSP.StudentId) AS TotalEligibleStudents,
						SUM(CASE WHEN AU.IsAccountUpdated = 1 THEN 1 ELSE 0 END) AS TotalVerifiedStudents,
						SUM(CASE WHEN AU.IsAccountUpdated = 1 AND PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE WHEN AU.IsAccountUpdated = 1 AND PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents
					FROM 
						tblLikelyEligibleStudents STD WITH(NOLOCK) 
					INNER JOIN 
						MstStudentPromotion MSP WITH(NOLOCK) ON MSP.SamagraId = STD.SamagraId
					--INNER JOIN 
					--	StudentClassesEligible CLASS WITH(NOLOCK) ON MSP.ClassId = CLASS.EligibleClassId
					INNER JOIN
						MstSchoolRegistration SR  WITH(NOLOCK) ON MSP.SchoolUDISECode = SR.UdiceCode
					INNER JOIN 
						RegStudent RS WITH(NOLOCK) ON RS.StudentId = MSP.StudentId
					LEFT JOIN 
						tblAccountUpdatedStudents  AU WITH(NOLOCK) ON RS.StudentId = AU.StudentId
					LEFT JOIN 
						TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON MSP.SamagraId = PP.BeneficiaryId 
							AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
							AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
							AND PP.BaneficiaryIsDeleted = 0							
					WHERE
						MSP.AcademicYear = @AcademicYear
						AND CAST(MSP.SamagraId AS bigint) != 0
						AND SR.SchoolMgmtGroupId = 1  --== STATE GOVERNMENT SCHOOL
						AND RS.GenderId = 2 --== Girls Students Only
				)

				SELECT
					SS.SpecialSchemeEng as SchemeName,
					SS.SpecialSchemeCode as SchemeCode,
					CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
					CAST((STD.TotalEligibleStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
					CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
					CAST((STD.TotalVerifiedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
					CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
					CAST((STD.TotalProcessedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
					CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
					CAST((STD.TotalPendingStudents * @SchemEligiblityAmount)  AS decimal(18,2)) AS TotalPendingStudentsAmount,
					@AvailableBudget AS TotalAvailableBudget,
					@TotalBudget AS TotalSanctionedBudget
				FROM tblStudentCount STD
				INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
				INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear
		END

		--===========================================================================
		--====================== HOSTEL KGBV - IV ===================================
		--===========================================================================

		ELSE  IF (@SchemeCode = 'Hostel')
			BEGIN
			
				-- CALCULATE AVAILABLE BUDGET FOR SCHEME
				SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
											WHERE BUDGET.BudgetRequestStatus = 2  
											AND BUDGET.IsActive = 1
											AND BUDGET.OfficeTypeId = @OfficeTypeId
											AND BUDGET.SchemeTypeId = @SchemeTypeId
											AND BUDGET.SchemeId = @SchemeId
											AND BUDGET.AcademicYearId = @AcademicYear
									),0)
				SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
							WHERE BUD.SchemeTypeId = @SchemeTypeId
								AND BUD.SchemeId = @SchemeId
								AND BUD.AcademicYear = @AcademicYear
								AND BUD.BaneficiaryCurrentStatus = 1
								AND BUD.BaneficiaryIsDeleted = 0
								AND BUD.BaneficiaryIsActive = 1
								AND BUD.ePaymentReprocessOrderNo = 0
								AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
									),0)
				SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				WITH tblStudentCount AS (
					SELECT
						@SchemeCode AS SchemeCode,
						COUNT(hstd.SamagraId) as TotalEligibleStudents,
						SUM(CASE WHEN hscheme.VerificationStatusId = 2 THEN 1 ELSE 0 END) AS TotalVerifiedStudents,
						SUM(CASE WHEN hscheme.VerificationStatusId = 2 AND PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE WHEN hscheme.VerificationStatusId = 2 AND PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents
					 FROM  RegHostelStudent  hstd with (nolock) 
					 INNER JOIN MstRegHostel  hr with (nolock) on  hr.HostelId = hstd.HostelId
					 LEFT JOIN  
						TrnHostelSchemeDistribution hscheme with (nolock) on hstd.SamagraId = hscheme.StudentSamagraId
																			AND hstd.AcademicYear = hscheme.AcademicYear
					 LEFT JOIN 
							TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON hstd.SamagraId = PP.BeneficiaryId 
								AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
								AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
								AND PP.ePaymentReprocessOrderNo = 0
								AND PP.BaneficiaryIsDeleted = 0
					 where 
						hr. HostelSubTypeCode = 1   -- KGBV-IV
						and hr.HostelTypeCode = 4  -- Hostel - SED
						and hstd.IsActive =1 
						and hstd.IsRegister =1 
						and hstd.IsLocked=1
						and hstd.AcademicYear = @AcademicYear
						and CAST(ISNULL(hstd.SamagraId,0) AS INT) != 0
				)

				SELECT
					SS.SpecialSchemeEng as SchemeName,
					SS.SpecialSchemeCode as SchemeCode,
					CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
					CAST((STD.TotalEligibleStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
					CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
					CAST((STD.TotalVerifiedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
					CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
					CAST((STD.TotalProcessedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
					CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
					CAST((STD.TotalPendingStudents * @SchemEligiblityAmount)  AS decimal(18,2)) AS TotalPendingStudentsAmount,
					@AvailableBudget AS TotalAvailableBudget,
					@TotalBudget AS TotalSanctionedBudget
				FROM tblStudentCount STD
				INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
				INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear

		END
	
		--===========================================================================
		--====================== CWSN Scheme 9 to 12 ==========================
		--===========================================================================

		ELSE  IF (@SchemeCode = 'CWSN9To12')
			BEGIN
			
				-- CALCULATE AVAILABLE BUDGET FOR SCHEME
				SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
											WHERE BUDGET.BudgetRequestStatus = 2  
											AND BUDGET.IsActive = 1
											AND BUDGET.OfficeTypeId = @OfficeTypeId
											AND (@OfficeTypeLevelId <> 3 OR BUDGET.DistrictId = @DistrictId)  -- CWSN district filter
											AND BUDGET.SchemeTypeId = @SchemeTypeId
											AND BUDGET.SchemeId = @SchemeId
											AND BUDGET.AcademicYearId = @AcademicYear
									),0)
				SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
							WHERE BUD.SchemeTypeId = @SchemeTypeId
								AND BUD.SchemeId = @SchemeId
								AND BUD.AcademicYear = @AcademicYear
								AND BUD.BaneficiaryCurrentStatus = 1
								AND BUD.BaneficiaryIsDeleted = 0
								AND BUD.BaneficiaryIsActive = 1
								AND BUD.ePaymentReprocessOrderNo = 0
								AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
									),0)
				SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				SET @SchemEligiblityAmount = 0;



				WITH tblStudentCount AS (
					SELECT
						@SchemeCode AS SchemeCode,
						COUNT(CWSN.StudentSamagraId) as TotalEligibleStudents,
						SUM(	CWSN.TransportationAllowance + 
								CWSN.BrailleStationeryMaterialAllowance +
								CWSN.EscortAllowance +
								CWSN.ReaderAllowance + 
								CWSN.StipendAllowance) AS TotalEligibleStudentsAmount,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 THEN 1 ELSE 0 END) AS TotalVerifiedStudents,
						SUM(CASE
								WHEN CWSN.SanctionStatus = 2 THEN 
									(CWSN.TransportationAllowance + 
									 CWSN.BrailleStationeryMaterialAllowance +
									 CWSN.EscortAllowance +
									 CWSN.ReaderAllowance + 
									 CWSN.StipendAllowance) 
								ELSE 0 END) AS TotalVerifiedStudentsAmount,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE
								WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NOT NULL THEN 
									(CWSN.TransportationAllowance + 
									 CWSN.BrailleStationeryMaterialAllowance +
									 CWSN.EscortAllowance +
									 CWSN.ReaderAllowance + 
									 CWSN.StipendAllowance) 
								ELSE 0 END) AS TotalProcessedStudentsAmount,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NULL THEN 
										(CWSN.TransportationAllowance + 
										CWSN.BrailleStationeryMaterialAllowance +
										CWSN.EscortAllowance +
										CWSN.ReaderAllowance + 
										CWSN.StipendAllowance)
								ELSE 0 END) AS TotalPendingStudentsAmount
						
					 FROM  
						TrnSchemeCWSNDistribution CWSN WITH(NOLOCK)
					 LEFT JOIN 
							TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON CWSN.StudentSamagraId = PP.BeneficiaryId 
								AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
								AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
								AND PP.ePaymentReprocessOrderNo = 0
								AND PP.BaneficiaryIsDeleted = 0
					 WHERE 
							CWSN.AcademicYear = @AcademicYear
								AND CAST(ISNULL(CWSN.StudentSamagraId, 0) AS INT) != 0
								AND ClassId BETWEEN 9 AND 12
								AND CWSN.IsActive = 1
								AND CWSN.CertificateIssueAuthorityID = 1
								AND CWSN.VerificationStatusId = 2
								AND CWSN.SanctionStatus = 2
								AND (CWSN.TransportationAllowance + 
										CWSN.BrailleStationeryMaterialAllowance +
										CWSN.EscortAllowance +
										CWSN.ReaderAllowance + 
										CWSN.StipendAllowance) !=0
							AND CWSN.SchemeId = @SchemeId
							AND (@OfficeTypeLevelId <> 3 OR EXISTS (SELECT 1 FROM MstSchoolRegistration SRD WITH(NOLOCK) WHERE SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId))  -- CWSN district filter
							--Uncommented DUPACC by Sagar 15/12/2026
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND ISNULL(PP.PaymentStatusId, 0) = 0 AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							--AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
						
				)
				SELECT
					SS.SpecialSchemeEng as SchemeName,
					SS.SpecialSchemeCode as SchemeCode,
					CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
					CAST(STD.TotalEligibleStudentsAmount AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
					CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
					CAST(STD.TotalVerifiedStudentsAmount AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
					CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
					CAST(STD.TotalProcessedStudentsAmount AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
					CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
					CAST(STD.TotalPendingStudentsAmount  AS decimal(18,2)) AS TotalPendingStudentsAmount,
					@AvailableBudget AS TotalAvailableBudget,
					@TotalBudget AS TotalSanctionedBudget
				FROM tblStudentCount STD
				INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
				INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear

		END
		--===========================================================================
		--====================== CWSN Scheme 1 to 8 ==========================
		--===========================================================================

		ELSE  IF (@SchemeCode = 'CWSN1To8')
			BEGIN
			
				-- CALCULATE AVAILABLE BUDGET FOR SCHEME
				SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
											WHERE BUDGET.BudgetRequestStatus = 2  
											AND BUDGET.IsActive = 1
											AND BUDGET.OfficeTypeId = @OfficeTypeId
											AND (@OfficeTypeLevelId <> 3 OR BUDGET.DistrictId = @DistrictId)  -- CWSN district filter
											AND BUDGET.SchemeTypeId = @SchemeTypeId
											AND BUDGET.SchemeId = @SchemeId
											AND BUDGET.AcademicYearId = @AcademicYear
									),0)
				SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
							WHERE BUD.SchemeTypeId = @SchemeTypeId
								AND BUD.SchemeId = @SchemeId
								AND BUD.AcademicYear = @AcademicYear
								AND BUD.BaneficiaryCurrentStatus = 1
								AND BUD.BaneficiaryIsDeleted = 0
								AND BUD.BaneficiaryIsActive = 1
								AND BUD.ePaymentReprocessOrderNo = 0
								AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
									),0)
				SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				SET @SchemEligiblityAmount = 0;



				WITH tblStudentCount AS (
					SELECT
						@SchemeCode AS SchemeCode,
						COUNT(CWSN.StudentSamagraId) as TotalEligibleStudents,
						SUM(	CWSN.TransportationAllowance + 
								CWSN.EscortAllowance +
								CWSN.ReaderAllowance + 
								CWSN.StipendAllowance) AS TotalEligibleStudentsAmount,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 THEN 1 ELSE 0 END) AS TotalVerifiedStudents,
						SUM(CASE
								WHEN CWSN.SanctionStatus = 2 THEN 
									(CWSN.TransportationAllowance + 
									 CWSN.EscortAllowance +
									 CWSN.ReaderAllowance + 
									 CWSN.StipendAllowance) 
								ELSE 0 END) AS TotalVerifiedStudentsAmount,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE
								WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NOT NULL THEN 
									(CWSN.TransportationAllowance + 
									 CWSN.EscortAllowance +
									 CWSN.ReaderAllowance + 
									 CWSN.StipendAllowance) 
								ELSE 0 END) AS TotalProcessedStudentsAmount,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents,
						SUM(CASE WHEN CWSN.SanctionStatus = 2 AND PP.BeneficiaryId IS NULL THEN 
										(CWSN.TransportationAllowance + 
										CWSN.EscortAllowance +
										CWSN.ReaderAllowance + 
										CWSN.StipendAllowance)
								ELSE 0 END) AS TotalPendingStudentsAmount
						
					 FROM  
						TrnSchemeCWSNDistribution CWSN WITH(NOLOCK)
					 LEFT JOIN 
							TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON CWSN.StudentSamagraId = PP.BeneficiaryId 
								AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
								AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
								AND PP.ePaymentReprocessOrderNo = 0
								AND PP.BaneficiaryIsDeleted = 0
					 WHERE 
							CWSN.AcademicYear = @AcademicYear
								AND CAST(ISNULL(CWSN.StudentSamagraId, 0) AS INT) != 0
								AND ClassId BETWEEN 1 AND 8
								AND CWSN.IsActive = 1
								AND CWSN.CertificateIssueAuthorityID = 1
								AND CWSN.VerificationStatusId = 2
								AND CWSN.SanctionStatus = 2
								AND (CWSN.TransportationAllowance + 
										CWSN.EscortAllowance +
										CWSN.ReaderAllowance + 
										CWSN.StipendAllowance) !=0
							AND CWSN.SchemeId = @SchemeId
							AND (@OfficeTypeLevelId <> 3 OR EXISTS (SELECT 1 FROM MstSchoolRegistration SRD WITH(NOLOCK) WHERE SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId))  -- CWSN district filter
							--AND CWSN.StudentName NOT LIKE '%?%'
							--AND ISNULL(LTRIM(RTRIM(CWSN.AccountNo)),'') != ''
							--AND ISNULL(CWSN.BankId,0) != 0
							--AND LEN(LTRIM(RTRIM(CWSN.AccountNo))) >= 10
							--AND LEN(LTRIM(RTRIM(CWSN.IfscCode))) >= 11

							--Uncommented DUPACC by Sagar 15/12/2026
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND ISNULL(PP.PaymentStatusId, 0) = 0 AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							--AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
						
				)
				SELECT
					SS.SpecialSchemeEng as SchemeName,
					SS.SpecialSchemeCode as SchemeCode,
					CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
					CAST(STD.TotalEligibleStudentsAmount AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
					CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
					CAST(STD.TotalVerifiedStudentsAmount AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
					CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
					CAST(STD.TotalProcessedStudentsAmount AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
					CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
					CAST(STD.TotalPendingStudentsAmount  AS decimal(18,2)) AS TotalPendingStudentsAmount,
					@AvailableBudget AS TotalAvailableBudget,
					@TotalBudget AS TotalSanctionedBudget
				FROM tblStudentCount STD
				INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
				INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear
		END
			--===========================================================================
		--====================== Apj Kalam Scheme ========================
		--===========================================================================

		ELSE IF (@SchemeCode = 'ApjKalam')
			BEGIN
			
			-- CALCULATE AVAILABLE BUDGET FOR SCHEME
			SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
										WHERE BUDGET.BudgetRequestStatus = 2  
										AND BUDGET.IsActive = 1
										AND BUDGET.SchemeTypeId = @SchemeTypeId
										AND BUDGET.SchemeId = @SchemeId
										AND BUDGET.AcademicYearId = @AcademicYear
								),0)
			SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
						WHERE BUD.SchemeTypeId = @SchemeTypeId
							AND BUD.SchemeId = @SchemeId
							AND BUD.AcademicYear = @AcademicYear
							AND BUD.BaneficiaryCurrentStatus = 1
							AND BUD.BaneficiaryIsDeleted = 0
							AND BUD.BaneficiaryIsActive = 1
							AND BUD.ePaymentReprocessOrderNo = 0
								),0)
			SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);
			WITH tblStudentCount AS (
			SELECT
					SS.SpecialSchemeCode AS SchemeCode,
					COUNT(APJ.StatusId) AS TotalEligibleStudents,
					SUM(IIF(APJ.StatusId = 2,1,0)) AS TotalVerifiedStudents,
					SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
					SUM(CASE WHEN PP.BeneficiaryId IS NULL AND APJ.StatusId = 2 THEN 1 ELSE 0 END) AS TotalPendingStudents --Added StatusId condition BY Sagar(26/11/2026)
				FROM 
					TrnSchemeApjAbdulKalam APJ WITH (NOLOCK) 
				INNER JOIN 
					MstYear MY ON APJ.AcademicYearid = MY.YearNo
				INNER JOIN 
					MstSSSpecialScheme SS ON MY.AcademicYear = SS.AcademicYear AND APJ.SchemeId = SS.SpecialSchemeId
				LEFT JOIN 
					TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON APJ.StudentSamagraId = PP.BeneficiaryId 
						AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
						AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
						AND PP.ePaymentReprocessOrderNo = 0
						AND PP.BaneficiaryIsDeleted = 0
				WHERE				
					APJ.StatusId IN(1,2)
					AND APJ.AcademicYearid = @AcademicYear
					AND CAST(APJ.StudentSamagraId AS bigint) != 0
				GROUP BY SS.SpecialSchemeCode			
			)
			SELECT
				SS.SpecialSchemeEng as SchemeName,
				SS.SpecialSchemeCode as SchemeCode,
				CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
				CAST((STD.TotalEligibleStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
				CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
				CAST((STD.TotalVerifiedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
				CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
				CAST((STD.TotalProcessedStudents * @SchemEligiblityAmount) AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
				CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
				CAST((STD.TotalPendingStudents * @SchemEligiblityAmount)  AS decimal(18,2)) AS TotalPendingStudentsAmount,
				@AvailableBudget AS TotalAvailableBudget,
				@TotalBudget AS TotalSanctionedBudget
			FROM tblStudentCount STD
			INNER JOIN MstSSSpecialScheme SS ON STD.SchemeCode = SS.SpecialSchemeCode
			INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear AND MY.YearNo = @AcademicYear
		END
	END
		ELSE IF(@SchemeTypeId = 1)
		BEGIN
			--===========================================================================
		--====================== ALL DEPARTMENTAL SCHEMES ========================
		--===========================================================================
			SELECT
				@EPaymentByOfficeTypeLevelId = scheme.EPaymentByOfficeTypeLevelId
			FROM MstScheme scheme  WITH(NOLOCK) 
			INNER JOIN MstYear MY WITH(NOLOCK) ON scheme.AcademicYear = MY.AcademicYear
			WHERE scheme.SchemeId = @SchemeId AND MY.YearNo = @AcademicYear

			SET @ProcessedBudget = isnull((SELECT SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)) FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
							WHERE BUD.SchemeTypeId = @SchemeTypeId
								AND BUD.SchemeId = @SchemeId
								AND BUD.AcademicYear = @AcademicYear
								AND BUD.BaneficiaryCurrentStatus = 1
								AND BUD.BaneficiaryIsDeleted = 0
								AND BUD.BaneficiaryIsActive = 1
								AND BUD.ePaymentReprocessOrderNo = 0
								AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
									),0)

			IF(@EPaymentByOfficeTypeLevelId = 1) -- STATE LEVEL
			BEGIN
				-- CALCULATE AVAILABLE BUDGET FOR SCHEME
				SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
											WHERE BUDGET.BudgetRequestStatus = 2  
											AND BUDGET.IsActive = 1
										--	AND BUDGET.DistrictId = @DistrictId
											AND BUDGET.OfficeTypeId = @OfficeTypeId
											AND BUDGET.SchemeTypeId = @SchemeTypeId
											AND BUDGET.SchemeId = @SchemeId
											AND BUDGET.AcademicYearId = @AcademicYear
									),0)
			
				SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				WITH tblStudentCount AS (
					SELECT
						MS.SchemeCode,
						COUNT(DepScheme.StudentId) AS TotalEligibleStudents,
						ISNULL(SUM(DepScheme.Amount),0) AS TotalEligibleStudentsAmount,
						COUNT(DepScheme.StudentId) AS TotalVerifiedStudents,
						ISNULL(SUM(DepScheme.Amount),0) AS TotalVerifiedStudentsAmount,
						SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN ISNULL(DepScheme.Amount,0) ELSE 0 END) AS TotalProcessedStudentsAmount,
						SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents,
						SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN ISNULL(DepScheme.Amount,0) ELSE 0 END) AS TotalPendingStudentsAmount
					FROM 
						TrnSchemeSanctionStatus DepScheme WITH (NOLOCK) 
					INNER JOIN 
						MstScheme MS WITH(NOLOCK) ON MS.SchemeCode = DepScheme.SchemeCode AND MS.SchemeId = DepScheme.SchemeId
									 AND DepScheme.AcademicYear = MS.AcademicYear
					INNER JOIN 
						MstYear MY WITH(NOLOCK) ON MS.AcademicYear = MY.AcademicYear
					LEFT JOIN 
						TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON DepScheme.SamagraId = PP.BeneficiaryId 
							AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
							AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
							AND PP.ePaymentReprocessOrderNo = 0
							AND PP.BaneficiaryIsDeleted = 0
					WHERE				
						DepScheme.SchemeId = @SchemeId
						AND MY.YearNo = @AcademicYear
					GROUP BY 
						MS.SchemeCode
				)

				SELECT
					SS.SchemeNameEng as SchemeName,
					SS.SchemeCode as SchemeCode,
					CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
					CAST(STD.TotalEligibleStudentsAmount AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
					CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
					CAST(STD.TotalVerifiedStudentsAmount AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
					CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
					CAST(STD.TotalProcessedStudentsAmount AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
					CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
					CAST(STD.TotalPendingStudentsAmount AS decimal(18,2)) AS TotalPendingStudentsAmount,
					@AvailableBudget AS TotalAvailableBudget,
					@TotalBudget AS TotalSanctionedBudget
				FROM tblStudentCount STD
				INNER JOIN
					MstScheme SS ON STD.SchemeCode = SS.SchemeCode
				INNER JOIN 
						MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
				WHERE
					MY.YearNo = @AcademicYear
			END
			ELSE IF(@EPaymentByOfficeTypeLevelId = 3) -- DISTRICT LEVEL
			BEGIN
				---- CALCULATE AVAILABLE BUDGET FOR SCHEME
				--SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
				--							WHERE BUDGET.BudgetRequestStatus = 2  
				--							AND BUDGET.IsActive = 1
				--							AND BUDGET.DistrictId = @DistrictId
				--							AND BUDGET.OfficeTypeId = @OfficeTypeId
				--							AND BUDGET.SchemeTypeId = @SchemeTypeId
				--							AND BUDGET.SchemeId = @SchemeId
				--							AND BUDGET.AcademicYearId = @AcademicYear
				--					),0)

				--SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				--WITH tblStudentCount AS (
				--	SELECT
				--		MS.SchemeCode,
				--		COUNT(DepScheme.StudentId) AS TotalEligibleStudents,
				--		ISNULL(SUM(DepScheme.Amount),0) AS TotalEligibleStudentsAmount,
				--		COUNT(DepScheme.StudentId) AS TotalVerifiedStudents,
				--		ISNULL(SUM(DepScheme.Amount),0) AS TotalVerifiedStudentsAmount,
				--		SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
				--		SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN ISNULL(DepScheme.Amount,0) ELSE 0 END) AS TotalProcessedStudentsAmount,
				--		SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents,
				--		SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN ISNULL(DepScheme.Amount,0) ELSE 0 END) AS TotalPendingStudentsAmount
				--	FROM 
				--		TrnSchemeSanctionStatus DepScheme WITH (NOLOCK) 
				--	INNER JOIN 
				--		MstScheme MS WITH(NOLOCK) ON MS.SchemeCode = DepScheme.SchemeCode AND MS.SchemeId = DepScheme.SchemeId
				--					 AND DepScheme.AcademicYear = MS.AcademicYear
				--	INNER JOIN 
				--		MstStudentPromotion MSP WITH(NOLOCK) ON msp.AcademicYear = @AcademicYear and DepScheme.AcademicYearId = MSP.AcademicYear AND DepScheme.StudentId = MSP.StudentId AND MSP.CurrentStatus = 1
				--	INNER JOIN 
				--		MstSchoolRegistration SR WITH(NOLOCK) ON MSP.SchoolUDISECode =  SR.UdiceCode AND SR.IsActive = 1 AND SR.DistrictId = @DistrictId
				--	INNER JOIN 
				--		MstYear MY WITH(NOLOCK) ON MS.AcademicYear = MY.AcademicYear
				--	LEFT JOIN 
				--		TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON DepScheme.SamagraId = PP.BeneficiaryId 
				--			AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
				--			AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
				--			AND PP.ePaymentReprocessOrderNo = 0
				--			AND PP.BaneficiaryIsDeleted = 0
				--	WHERE				
				--		DepScheme.SchemeId = @SchemeId
				--		AND MY.YearNo = @AcademicYear
				--	GROUP BY 
				--		MS.SchemeCode
				--)

				--SELECT
				--	SS.SchemeNameEng as SchemeName,
				--	SS.SchemeCode as SchemeCode,
				--	CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
				--	CAST(STD.TotalEligibleStudentsAmount AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
				--	CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
				--	CAST(STD.TotalVerifiedStudentsAmount AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
				--	CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
				--	CAST(STD.TotalProcessedStudentsAmount AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
				--	CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
				--	CAST(STD.TotalPendingStudentsAmount AS decimal(18,2)) AS TotalPendingStudentsAmount,
				--	@AvailableBudget AS TotalAvailableBudget,
				--	@TotalBudget AS TotalSanctionedBudget
				--FROM tblStudentCount STD
				--INNER JOIN
				--	MstScheme SS ON STD.SchemeCode = SS.SchemeCode
				--INNER JOIN 
				--		MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
				--WHERE
				--	MY.YearNo = @AcademicYear
				-- CALCULATE AVAILABLE BUDGET FOR SCHEME
				SELECT @TotalBudget =ISNULL(SUM(BUDGET.TotalBudgetRequested),0) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
											WHERE BUDGET.BudgetRequestStatus = 2  
											AND BUDGET.IsActive = 1
											AND BUDGET.DistrictId = @DistrictId
											AND BUDGET.OfficeTypeId = @OfficeTypeId
											AND BUDGET.SchemeTypeId = @SchemeTypeId
											AND BUDGET.SchemeId = @SchemeId
											AND BUDGET.AcademicYearId = @AcademicYear
									

				SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0);

				WITH tblStudentCount AS (
					SELECT						
						MS.SchemeId,
						COUNT(DepScheme.StudentId) AS TotalEligibleStudents,
						SUM(DepScheme.Amount) AS TotalEligibleStudentsAmount,
						COUNT(DepScheme.StudentId) AS TotalVerifiedStudents,
						SUM(DepScheme.Amount) AS TotalVerifiedStudentsAmount,
						SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN 1 ELSE 0 END) AS TotalProcessedStudents,
						SUM(CASE WHEN PP.BeneficiaryId IS NOT NULL THEN DepScheme.Amount ELSE 0 END) AS TotalProcessedStudentsAmount,
						SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN 1 ELSE 0 END) AS TotalPendingStudents,
						SUM(CASE WHEN PP.BeneficiaryId IS NULL THEN DepScheme.Amount ELSE 0 END) AS TotalPendingStudentsAmount
					FROM 
						TrnSchemeSanctionStatus DepScheme WITH (NOLOCK) 
					INNER JOIN 
						MstScheme MS WITH(NOLOCK) ON MS.SchemeId = DepScheme.SchemeId AND DepScheme.AcademicYear = MS.AcademicYear
					INNER JOIN 
						MstStudentPromotion MSP WITH(NOLOCK) ON DepScheme.StudentId = MSP.StudentId AND DepScheme.AcademicYearId = MSP.AcademicYear AND msp.AcademicYear = @AcademicYear
					INNER JOIN 
						MstSchoolRegistration SR WITH(NOLOCK) ON MSP.SchoolUDISECode =  SR.UdiceCode 					
					LEFT JOIN 
						TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK) ON DepScheme.SamagraId = PP.BeneficiaryId 
							AND PP.SchemeTypeId = @SchemeTypeId AND PP.SchemeId = @SchemeId 
							AND PP.AcademicYear = @AcademicYear AND PP.BaneficiaryCurrentStatus = 1
							AND PP.ePaymentReprocessOrderNo = 0
							AND PP.BaneficiaryIsDeleted = 0
					WHERE				
						DepScheme.SchemeId = @SchemeId
						AND DepScheme.AcademicYearId = @AcademicYear
						AND MSP.CurrentStatus = 1
						AND SR.IsActive = 1
						AND SR.DistrictId = @DistrictId
					GROUP BY 
						MS.SchemeId
				)

				SELECT
					SS.SchemeNameEng as SchemeName,
					SS.SchemeCode as SchemeCode,
					CAST(STD.TotalEligibleStudents AS INT) AS TotalEligibleStudents,
					CAST(STD.TotalEligibleStudentsAmount AS decimal(18,2)) AS TotalEligibleStudentsAmount ,
					CAST(STD.TotalVerifiedStudents AS INT) AS TotalVerifiedStudents,
					CAST(STD.TotalVerifiedStudentsAmount AS decimal(18,2)) AS TotalVerifiedStudentsAmount ,
					CAST(STD.TotalProcessedStudents AS INT) AS TotalProcessedStudents,
					CAST(STD.TotalProcessedStudentsAmount AS decimal(18,2)) AS TotalProcessedStudentsAmount ,
					CAST(STD.TotalPendingStudents AS INT) AS TotalPendingStudents,
					CAST(STD.TotalPendingStudentsAmount AS decimal(18,2)) AS TotalPendingStudentsAmount,
					@AvailableBudget AS TotalAvailableBudget,
					@TotalBudget AS TotalSanctionedBudget
				FROM tblStudentCount STD
				INNER JOIN
					MstScheme SS ON STD.SchemeId = SS.SchemeId		
			END

		END
SET ARITHABORT OFF;
END

--==================================

