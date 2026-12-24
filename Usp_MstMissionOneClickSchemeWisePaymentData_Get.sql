USE [SchoolEducationPortal3.0_PS_11_09_26]
GO
/****** Object:  StoredProcedure [dbo].[Usp_MstMissionOneClickSchemeWisePaymentData_Get]    Script Date: 22-12-2026 17:52:54 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
ALTER PROCEDURE [dbo].[Usp_MstMissionOneClickSchemeWisePaymentData_Get]
@AcademicYear INT,
@SchemeTypeId INT,
@SchemeId INT,
@GeneratedByOffice VARCHAR(15),
@GeneratedByLoginId  VARCHAR(50),
@GeneratedByIP VARCHAR(45),
@DistrictId INT ,
@OfficeTypeId INT,
@OfficeTypeLevelId INT  -- CWSN district level (Kapil, 2026-12): 3 = District, else HO
AS
BEGIN
SET NOCOUNT ON;
	BEGIN TRY
		DECLARE @SchemeCode VARCHAR(50) = '', 
				@SchemEligiblityAmount decimal(18,2) = 0, 
				@SchemeName VARCHAR(200) = '', 
				@EligibleClasses VARCHAR(200) = '' , 
				@EPaymentByOfficeTypeLevelId SMALLINT = 0;

		DECLARE @AvailableBudget DECIMAL(18,2) = 0, 
				@TotalBudget DECIMAL(18,2) = 0,
				@ProcessedBudget DECIMAL(18,2) = 0,
				@BaneficaryEligiblityAmount DECIMAL(18,2) = 0,
				@NPCIUserId VARCHAR(20) = '',
				@NPCIUserName VARCHAR(20) = '',
				@RecordCount int = 0,
				@ResponseStatus bit = 0,
				@ResponseMsg varchar(500) = '',
				@ePOSTATUS bit = 0,
				@ePOMsg varchar(100) = '',
				@AgencyCode VARCHAR(5) = '',
				@TotalBenficiaryCount int = 0,
				@TotalBeneficiaryAmount decimal(18,2) = 0;

		-- CREATE TEMP TABLE TO GENERATE EPO Number AND FILE NAME
		CREATE TABLE #TEMP
				(
					StatusCode BIT,
					StatusMessage VARCHAR(100),
					ePOFileName VARCHAR(24),
					ePaymentNumber BIGINT,
					ePaymentReprocessNumber BIGINT,
					EpoReferenceNo VARCHAR(30),
					SchemeId INT,
					AcademicYear INT,
					SchemeTypeId INT,
					ePOPaymentFileSrNo INT
				);
		

		-- =============== SPECIAL SCHEME ===============
		IF(@SchemeTypeId = 2)
		BEGIN

			BEGIN TRANSACTION 
		-- SET SCHEME DETAILS
			SELECT
				@SchemeCode = SS.SpecialSchemeCode,
				@SchemeName = SS.SpecialSchemeEng,
				@SchemEligiblityAmount = SS.Amount,
				@EligibleClasses = SS.Classids
			FROM MstSSSpecialScheme SS  WITH(NOLOCK) 
			INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
			WHERE SS.SpecialSchemeId = @SchemeId AND MY.YearNo = @AcademicYear

			-- GET ELIGIBLE CLASSES FOR THE RELAVENT SCHEME	
			SELECT EC.splitdata AS EligibleClassId INTO #StudentClassesEligible FROM fnSplitString(@EligibleClasses) EC
	
		--===========================================================================
		--========================== Uniform Distribution ===========================
		--===========================================================================
			
			IF (@SchemeCode = 'Uniform')
			BEGIN
							SET @NPCIUserId = 'NBE54N9';
							SET @NPCIUserName = 'SAMAGRA SHIKSHA INTERVENTIONS OF FREE UN';
							SET @AgencyCode = 'MP023';

							-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
					IF (@ePOSTATUS = 1)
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
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						SET @BaneficaryEligiblityAmount = isnull((SELECT SS.Amount FROM MstSSSpecialScheme SS 
															INNER JOIN MstYear AY on SS.AcademicYear = AY.AcademicYear
															WHERE SS.SpecialSchemeId =  @SchemeId
															AND AY.YearNo = @AcademicYear 
															AND @SchemeTypeId = 2),0)
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = CAST (@AvailableBudget/@BaneficaryEligiblityAmount AS INT)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL(@SchemEligiblityAmount,0) ,UD.StudentSamagraId ,RS.StudentNameEng,
								LEFT(RS.SamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM TrnSchemeUniformDistribution UD  
							INNER JOIN RegStudent RS WITH(NOLOCK) ON UD.StudentSamagraId = RS.SamagraId and RS.SAMAGRAID != '000000000' AND RS.IsActive = 1
							INNER JOIN MstStudentPromotion MSP  WITH(NOLOCK) ON  RS.StudentId = MSP.StudentId and MSP.CurrentStatus = 1 AND 
																				 MSP.AcademicYear = UD.AcademicYear AND MSP.SchoolUdiseCode = UD.SchoolUdiceCode
																				 and MSP.ClassId = UD.ClassId
							INNER JOIN MstSchoolRegistration SR WITH(NOLOCK) ON MSP.SchoolUdiseCode = SR.UdiceCode

							INNER JOIN #StudentClassesEligible CLS WITH(NOLOCK) ON CLS.EligibleClassId = MSP.ClassId
							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON UD.SchemeId = TMP.SchemeId AND UD.AcademicYear = TMP.AcademicYear
							WHERE UD.AcademicYear = @AcademicYear
							AND UD.SchemeId = @SchemeId
							AND UD.BRCVerificationStatusId = 2
							AND SR.SchoolMgmtGroupId = 1
							AND SR.SpecialSchoolId not in (13,14)
							AND UD.IsActive = 1
							AND SR.DistrictId = @DistrictId
							AND MSP.SamagraId != '000000000'
							AND RS.StudentNameEng NOT LIKE '%?%'

							-- VALIDATE ACCOUNT DETAILS
							AND ISNULL(UD.AccountNo,'NA') != 'NA'
							AND LEN(UD.AccountNo) > 8
							AND ISNULL(UD.IfscCode,'NA')  != 'NA'
							AND ISNULL(UD.BankId,0) != 0
							-- VALIDATE ACCOUNT DETAILS

							--AND ISNULL(RS.FamilySamagraId ,'') != ''
							AND isnull(UD.PaymentStatus,0) = 0
						    --AND SR.UdiceCode NOT IN (SELECT SchoolUdiseCode FROM TrnSchemeUniformDistributionNotEligibleSchools)
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId = UD.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN with(nolock)  WHERE 
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId AND  UD.StudentSamagraId  = BEN.BeneficiaryId
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  

							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess  PP  
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE UD
								SET UD.PaymentStatus = 1
								, UD.PaymentResponseDate = GETDATE()
								, UD.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnSchemeUniformDistribution UD  
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON UD.StudentSamagraId = PP.BeneficiaryId
																									and ud.AcademicYear = PP.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(UD.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
					END
			END
			--===========================================================================
		--========================== LAPTOP Distribution ===========================
		--===========================================================================
			
			ELSE IF (@SchemeCode = 'Laptop')
			BEGIN
							SET @NPCIUserId = '0021889';
							SET @NPCIUserName = 'PRATIBHASHALI VIDHYARTHI LAPTOP YOJANA';
							SET @AgencyCode = 'MP002';

							-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
					IF (@ePOSTATUS = 1)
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
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						SET @BaneficaryEligiblityAmount = isnull((SELECT SS.Amount FROM MstSSSpecialScheme SS 
															INNER JOIN MstYear AY on SS.AcademicYear = AY.AcademicYear
															WHERE SS.SpecialSchemeId =  @SchemeId
															AND AY.YearNo = @AcademicYear 
															AND @SchemeTypeId = 2),0)
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = CAST (@AvailableBudget/@BaneficaryEligiblityAmount AS INT)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL(@SchemEligiblityAmount,0) ,ss.rollno , SS.stud_name,
								LEFT(ss.rollno, 100),ss.IfscCode, ss.BankName ,ss.AccountNumber ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM MstSpecialSchemeStudentData SS
							INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON MY.YearNo = TMP.AcademicYear AND SS.SpecialSchemeId  = TMP.SchemeId
							WHERE MY.YearNo = @AcademicYear
							AND SS.SpecialSchemeId = @SchemeId
							AND SS.IsUpdated = 1
							AND SS.IsDisQualified = 0
							AND SS.IsActive = 1
							AND isnull(SS.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN with(nolock)  WHERE 
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId AND  SS.rollno = BEN.BeneficiaryId
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  

							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess  PP  
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE SS
								SET SS.PaymentStatus = 1
								, SS.PaymentResponseDate = GETDATE()
								, SS.PaymentFileGeneratedOn = GETDATE()
								, SS.PaymentXmlFileName = TMP.ePOFileName
								FROM 
									MstSpecialSchemeStudentData SS
								INNER JOIN 
									MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON SS.rollno = PP.BeneficiaryId
																									and MY.YearNo = PP.AcademicYear
																									and ss.SpecialSchemeId = pp.SchemeId
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(SS.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
					END
			END
		--=====================================================================================================================================
		-- ============= Sanitary Hygiene Distribution Class 7th To 8th  || OR || Sanitary Hygiene Distribution Class 9th To 12th =============
		--=====================================================================================================================================
			ELSE IF (@SchemeCode = 'Sanitary7to8' OR @SchemeCode = 'Sanitary9to12') 
			BEGIN
							SET @NPCIUserId = '0021889';
							SET @NPCIUserName = 'MP Sanitary Hygiene Distribution SCHEME';
							SET @AgencyCode = 'MP002'

						-- CREATE TEMP TABLE TO GENERATE EPO Number AND FILE NAME
							
							-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
					IF (@ePOSTATUS = 1)
					BEGIN
						-- CALCULATE AVAILABLE BUDGET FOR SCHEME
						SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
													WHERE BUDGET.BudgetRequestStatus = 2 
													AND BUDGET.IsActive = 1
													--AND BUDGET.DistrictId = @DistrictId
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
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						SET @BaneficaryEligiblityAmount = isnull((SELECT SS.Amount FROM MstSSSpecialScheme SS   with(nolock)
															INNER JOIN MstYear AY on SS.AcademicYear = AY.AcademicYear
															WHERE SS.SpecialSchemeId =  @SchemeId
															AND AY.YearNo = @AcademicYear 
															AND @SchemeTypeId = 2),0)
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = CAST (@AvailableBudget/@BaneficaryEligiblityAmount AS INT)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END
							SELECT  * INTO #TEMPINVALID FROM (SELECT 
								DUPRS.SamagraId 
							FROM 
								REGSTUDENT DUPRS WITH(NOLOCK)
							WHERE 
								CAST(DUPRS.SamagraId AS bigint) != 0
							GROUP BY 
								DUPRS.SAMAGRAID 
							HAVING 
								COUNT(DUPRS.SAMAGRAID) > 1 
							UNION
							SELECT 
								DUPACC.SamagraId
							FROM 
								RegStudentDuplicateBankAccountDetails DUPACC  WITH(NOLOCK)
							WHERE 
								 CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0
							UNION
							SELECT
								INVALID.SamagraId
							FROM 
								tblInvalidStudentData INVALID  WITH(NOLOCK)
							WHERE 
								CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 
							UNION 
							SELECT 
								SanINVALID.StudentSamagraId AS SamagraId
							FROM InvalidDataForSanitaryHygieneScheme SanINVALID WITH(NOLOCK) 
							WHERE SanINVALID.AcademicYear  = @AcademicYear
							UNION 
							SELECT 
								SanDupp.StudentSamagraId AS SamagraId
							FROM TrnSchemeSanitaryHygieneDistribution SanDupp  WITH(NOLOCK)
							 WHERE SanDupp.AcademicYear = @AcademicYear  AND  CAST(ISNULL(SanDupp.StudentSamagraId,0) AS INT) != 0 AND SanDupp.ISACTIVE= 1

							UNION

							SELECT BEN.BeneficiaryId AS SamagraId
							FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN  with(nolock) WHERE 
								BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
								AND BEN.SchemeTypeId = @SchemeTypeId  AND BEN.BaneficiaryCurrentStatus = 1
							) AS tbl_StudentsNotIncluded
							CREATE NONCLUSTERED INDEX IX_TEMPINVALID_SamagraId ON #TEMPINVALID(SamagraId);
							-- MAIN QUERY
							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode ,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted,GeneratedByLoginId
							)
							SELECT TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL))  AS VARCHAR(5)), 5) + 'E' ,
								ISNULL(@SchemEligiblityAmount,0) ,MSP.SamagraId ,RS.StudentNameEng,
								LEFT(RS.SamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM MstStudentPromotion MSP WITH(NOLOCK) 
							INNER JOIN MstSchoolRegistration SR WITH(NOLOCK) ON MSP.SchoolUDISECode = SR.UdiceCode
							INNER JOIN RegStudent RS WITH(NOLOCK) ON MSP.SamagraId = RS.SamagraId AND RS.SAMAGRAID != '000000000' AND RS.IsActive = 1
							INNER JOIN #StudentClassesEligible CLS WITH(NOLOCK) ON CLS.EligibleClassId = MSP.ClassId
							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON MSP.AcademicYear = TMP.AcademicYear
							LEFT JOIN #TEMPINVALID Invalid WITH (NOLOCK) ON RS.SamagraId = Invalid.SamagraId
							LEFT JOIN TrnSchemeSanitaryHygieneDistribution san WITH (NOLOCK) ON msp.SamagraId = san.StudentSamagraId 
														and msp.AcademicYear = san.AcademicYear
							WHERE 
							san.StudentSamagraId IS NULL AND
							Invalid.SamagraId IS NULL AND
							MSP.AcademicYear = @AcademicYear
							AND MSP.CurrentStatus = 1
							AND RS.GenderId = 2
							AND MSP.SamagraId != '000000000'
							AND ISNULL(RS.AccountNo,'NA') != 'NA' 
							AND ISNULL(RS.IFSCCode,'NA')  != 'NA'
							AND ISNULL(RS.BankId,0) != 0
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND SR.SchoolMgmtGroupId = 1
							AND LEN(RS.AccountNo) >= 8
							
							DROP TABLE #TEMPINVALID;
							SELECT 
							-- SET BANIFICIARY COUNT AND AMOUNT
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP  
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								
								-- ============ UPDATE AND INSERT Records into TrnSchemeSanitaryHygieneDistribution Table =================

								-- ===== UPDATE RECORDS ======
								UPDATE SHD
								SET
									SHD.IsActive = 1
									,SHD.LastUpdatedByOfficeCode = @GeneratedByOffice
									,SHD.LastUpdatedOn = GETDATE()
									,SHD.LastUpdatedByIp = @GeneratedByIP
									,SHD.PaymentStatusId = 1
									,SHD.PaymentFileName = TMP.ePOFileName
									,SHD.PaymentRefrenceId = NULL
									,SHD.PaymentStatusRemark = NULL
									,SHD.PaymentStatusOn = GETDATE()
								FROM TrnSchemeSanitaryHygieneDistribution SHD
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON SHD.StudentSamagraId = PP.BeneficiaryId 
									 and SHD.AcademicYear = pp.AcademicYear

								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1

								-- ===== INSERT RECORDS ==========
								INSERT INTO TrnSchemeSanitaryHygieneDistribution 
								(
								SchemeId ,SchemeCode ,AcademicYear ,SchoolUdiceCode ,ClassId ,StudentSamagraId
								,StudentName ,FatherName ,BankId ,IfscCode ,AccountHolderName ,AccountNo
								,SchemeAmount ,IsActive ,LastUpdatedByOfficeCode ,LastUpdatedOn ,LastUpdatedByIp
								,PaymentStatusId , PaymentFileName, PaymentStatusOn,GenderId)

								SELECT  PP.SchemeId , PP.SchemeCode ,PP.AcademicYear ,MSP.SchoolUDISECode ,MSP.ClassId ,MSP.SamagraId
								,pp.BeneficiaryName ,RS.FatherName ,RS.BankId ,PP.BankIFSCCode ,RS.AccountHolderName ,PP.BankAccountNo
								,PP.BeneficiaryCreditAmount ,1 ,@GeneratedByOffice ,GETDATE() ,@GeneratedByIP
								,1 , TMP.ePOFileName, GETDATE(), RS.GenderId
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP with(nolock)
								INNER JOIN
									MstStudentPromotion MSP WITH(NOLOCK)  ON MSP.SamagraId = PP.BeneficiaryId AND PP.AcademicYear = MSP.AcademicYear 
								INNER JOIN 
									REGSTUDENT RS WITH(NOLOCK) ON MSP.SamagraId = RS.SamagraId AND RS.SAMAGRAID != '000000000' AND RS.IsActive = 1
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
								WHERE  MSP.AcademicYear = @AcademicYear
								AND NOT EXISTS (SELECT SHD.StudentSamagraId FROM TrnSchemeSanitaryHygieneDistribution SHD WITH(NOLOCK) WHERE SHD.StudentSamagraId = PP.BeneficiaryId and MSP.AcademicYear = SHD.AcademicYear  )

								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
					END
			
			END

		--===========================================================================
		--=========================== HOSTEL KGBV - IV ==============================
		--===========================================================================
			ELSE  IF (@SchemeCode = 'Hostel')
			BEGIN
							SET @NPCIUserId = '0021889';
							SET @NPCIUserName = 'MP Hostel KGBV-IV SCHEME';
							SET @AgencyCode = 'MP002'
						-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
					IF (@ePOSTATUS = 1)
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
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						SET @BaneficaryEligiblityAmount = isnull((SELECT SS.Amount FROM MstSSSpecialScheme SS   with(nolock)
															INNER JOIN MstYear AY on SS.AcademicYear = AY.AcademicYear
															WHERE SS.SpecialSchemeId =  @SchemeId
															AND AY.YearNo = @AcademicYear 
															AND @SchemeTypeId = 2),0)
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = CAST (@AvailableBudget/@BaneficaryEligiblityAmount AS INT)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL(@SchemEligiblityAmount,0) ,hscheme.StudentSamagraId ,hscheme.StudentName,
								LEFT(hscheme.StudentSamagraId, 100),hscheme.IfscCode, MB.BankName ,hscheme.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM RegHostelStudent  hstd with (nolock) 
							 INNER JOIN MstRegHostel  hr with (nolock) on  hr.HostelId = hstd.HostelId  
							 INNER  JOIN TrnHostelSchemeDistribution hscheme with (nolock) on hstd.SamagraId = hscheme.StudentSamagraId

							INNER JOIN MstBank MB  WITH(NOLOCK) ON hscheme.BANKID= MB.BANKID
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON hscheme.SSchemeId = TMP.SchemeId AND hscheme.AcademicYear = TMP.AcademicYear
							WHERE hscheme.AcademicYear = @AcademicYear
							AND hscheme.SSchemeId = @SchemeId
							AND hscheme.VerificationStatusId = 2
							AND hstd.IsActive =1 
							AND hstd.IsRegister =1 
							AND hstd.IsLocked=1
							AND hstd.AcademicYear = @AcademicYear
							AND hscheme.StudentName NOT LIKE '%?%'
							AND CAST(isnull( hscheme.StudentSamagraId , 0) as int) != 0
							AND isnull(hscheme.PaymentStatus,0) = 0
							AND hscheme.StudentSamagraId NOT IN (SELECT DUPACC.SamagraId FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE  CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND hscheme.StudentSamagraId NOT IN (SELECT INVALID.SamagraId FROM tblInvalidStudentData INVALID  with(nolock) WHERE CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND hscheme.StudentSamagraId NOT IN (SELECT BEN.BeneficiaryId FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE 
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  

							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP 
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE Hostel
								SET Hostel.PaymentStatus = 1
								, Hostel.PaymentResponseDate = GETDATE()
								, Hostel.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnHostelSchemeDistribution Hostel 
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON Hostel.StudentSamagraId = PP.BeneficiaryId
									and Hostel.AcademicYear = pp.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(Hostel.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
					END
			END

		--============================================================================================
		--=========================== CWSN SCHEME DISTRIBUTIOIN 9 TO 12 ==============================
		--============================================================================================
			ELSE  IF (@SchemeCode = 'CWSN9TO12')
			BEGIN
				-- ============= COMMON (HO + District) =============

						DECLARE @ProcessedStudentsCount int = 0,@BaneficaryEligiblityCount int = 0;

							SET @NPCIUserId = '0021889';
							SET @NPCIUserName = 'MP CWSN 9 TO 12';
							SET @AgencyCode = 'MP002'
						-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
				-- ============= START For CWSN DISTRICT LEVEL (DEO 9-12) User: OfficeTypeLevelId = 3 =============
				IF(@OfficeTypeLevelId = 3)
				BEGIN
					IF (@ePOSTATUS = 1)
					BEGIN
						-- CALCULATE AVAILABLE BUDGET FOR SCHEME
						SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
													WHERE BUDGET.BudgetRequestStatus = 2 
													AND BUDGET.IsActive = 1
													AND BUDGET.OfficeTypeId = @OfficeTypeId
													AND BUDGET.DistrictId = @DistrictId  -- District filter
													AND BUDGET.SchemeTypeId = @SchemeTypeId
													AND BUDGET.SchemeId = @SchemeId
													AND BUDGET.AcademicYearId = @AcademicYear
											),0)
						 SELECT @ProcessedStudentsCount = ISNULL( COUNT(BUD.BeneficiaryId),0), @ProcessedBudget = ISNULL(SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)),0) 
												 FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
												 WHERE BUD.SchemeTypeId = @SchemeTypeId
													   AND BUD.SchemeId = @SchemeId
													   AND BUD.AcademicYear = @AcademicYear
													   AND BUD.BaneficiaryCurrentStatus = 1
													   AND BUD.BaneficiaryIsDeleted = 0
													   AND BUD.BaneficiaryIsActive = 1
													   AND BUD.ePaymentReprocessOrderNo = 0
													   AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						;WITH tblReadyForDisbursed AS( 
								SELECT CWSN.StudentSamagraId,							
									CWSN.TransportationAllowance + 
									CWSN.BrailleStationeryMaterialAllowance +
									CWSN.EscortAllowance +
									CWSN.ReaderAllowance + 
									CWSN.StipendAllowance AS TotalAllowance
							FROM TrnSchemeCWSNDistribution CWSN WITH(NOLOCK)
							INNER JOIN MstSchoolRegistration SRD WITH(NOLOCK) ON SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId  -- District filter
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 
							WHERE CWSN.AcademicYear = @AcademicYear
								AND CAST(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT) != 0
								AND CWSN.ClassId BETWEEN 9 AND 12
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
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
						),
						 CumulativeAllowances AS (
						SELECT 
							StudentSamagraId,
							TotalAllowance,
							SUM(TotalAllowance) OVER (ORDER BY TotalAllowance  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal
						FROM 
							tblReadyForDisbursed
					)
					SELECT 
						StudentSamagraId ,
						TotalAllowance,
						RunningTotal
						INTO #tblCWSN_PaymentReady_Dist
					FROM 
						CumulativeAllowances
					WHERE 
						RunningTotal <= @AvailableBudget

					SELECT 
						@BaneficaryEligiblityCount = COUNT(StudentSamagraId) ,
						@BaneficaryEligiblityAmount = SUM(TotalAllowance)
					FROM 
						#tblCWSN_PaymentReady_Dist
					WHERE 
						RunningTotal <= @AvailableBudget
	

						SET @RecordCount = 0;
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = (SELECT COUNT(StudentSamagraId) FROM #tblCWSN_PaymentReady_Dist)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL((CWSN.TransportationAllowance + 
								 CWSN.BrailleStationeryMaterialAllowance +
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance),0) ,CWSN.StudentSamagraId ,RS.StudentNameEng,
								LEFT(CWSN.StudentSamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM TrnSchemeCWSNDistribution CWSN
							INNER JOIN MstSchoolRegistration SRD WITH(NOLOCK) ON SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId  -- District filter
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 
							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID AND RS.BANKID != 0
							INNER JOIN #tblCWSN_PaymentReady_Dist PR ON CWSN.StudentSamagraId = PR.StudentSamagraId
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON CWSN.SchemeId = TMP.SchemeId AND CWSN.AcademicYear = TMP.AcademicYear
							WHERE CWSN.AcademicYear = @AcademicYear
							AND CWSN.SchemeId = @SchemeId
							AND CWSN.VerificationStatusId = 2
							AND CWSN.SanctionStatus = 2
							and cast(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT )!= 0
							AND CWSN.IsActive =1 
							AND CWSN.ClassId BETWEEN 9 AND 12
							AND CWSN.CertificateIssueAuthorityID = 1
							AND (CWSN.TransportationAllowance + 
								 CWSN.BrailleStationeryMaterialAllowance +
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance) != 0 
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
							
							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP 
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE CWSN
								SET CWSN.PaymentStatus = 1
								, CWSN.PaymentResponseDate = GETDATE()
								, CWSN.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnSchemeCWSNDistribution CWSN 
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON CWSN.StudentSamagraId = PP.BeneficiaryId
									and CWSN.AcademicYear = PP.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(CWSN.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
						
						DROP TABLE #tblCWSN_PaymentReady_Dist;

					END
				END
				-- ============= END For CWSN DISTRICT LEVEL (DEO 9-12) User =============
				-- ============= START For CWSN STATE (HO / CPI) User =============
				ELSE IF(@OfficeTypeLevelId = 1)  -- HO / State level (Kapil, 2026-12)
				BEGIN
					IF (@ePOSTATUS = 1)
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
						 SELECT @ProcessedStudentsCount = ISNULL( COUNT(BUD.BeneficiaryId),0), @ProcessedBudget = ISNULL(SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)),0) 
												 FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
												 WHERE BUD.SchemeTypeId = @SchemeTypeId
													   AND BUD.SchemeId = @SchemeId
													   AND BUD.AcademicYear = @AcademicYear
													   AND BUD.BaneficiaryCurrentStatus = 1
													   AND BUD.BaneficiaryIsDeleted = 0
													   AND BUD.BaneficiaryIsActive = 1
													   AND BUD.ePaymentReprocessOrderNo = 0
													   AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						;WITH tblReadyForDisbursed AS( 
								SELECT CWSN.StudentSamagraId,							
									CWSN.TransportationAllowance + 
									CWSN.BrailleStationeryMaterialAllowance +
									CWSN.EscortAllowance +
									CWSN.ReaderAllowance + 
									CWSN.StipendAllowance AS TotalAllowance
							FROM TrnSchemeCWSNDistribution CWSN WITH(NOLOCK)
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 
							WHERE CWSN.AcademicYear = @AcademicYear
								AND CAST(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT) != 0
								AND CWSN.ClassId BETWEEN 9 AND 12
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
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
						),
						 CumulativeAllowances AS (
						SELECT 
							StudentSamagraId,
							TotalAllowance,
							SUM(TotalAllowance) OVER (ORDER BY TotalAllowance  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal
						FROM 
							tblReadyForDisbursed
					)
					SELECT 
						StudentSamagraId ,
						TotalAllowance,
						RunningTotal
						INTO #tblCWSN_PaymentReady
					FROM 
						CumulativeAllowances
					WHERE 
						RunningTotal <= @AvailableBudget

					SELECT 
						@BaneficaryEligiblityCount = COUNT(StudentSamagraId) ,
						@BaneficaryEligiblityAmount = SUM(TotalAllowance)
					FROM 
						#tblCWSN_PaymentReady
					WHERE 
						RunningTotal <= @AvailableBudget
	

						SET @RecordCount = 0;
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = (SELECT COUNT(StudentSamagraId) FROM #tblCWSN_PaymentReady)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL((CWSN.TransportationAllowance + 
								 CWSN.BrailleStationeryMaterialAllowance +
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance),0) ,CWSN.StudentSamagraId ,RS.StudentNameEng,
								LEFT(CWSN.StudentSamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM TrnSchemeCWSNDistribution CWSN
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 
							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID AND RS.BANKID != 0
							INNER JOIN #tblCWSN_PaymentReady PR ON CWSN.StudentSamagraId = PR.StudentSamagraId
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON CWSN.SchemeId = TMP.SchemeId AND CWSN.AcademicYear = TMP.AcademicYear
							WHERE CWSN.AcademicYear = @AcademicYear
							AND CWSN.SchemeId = @SchemeId
							AND CWSN.VerificationStatusId = 2
							AND CWSN.SanctionStatus = 2
							and cast(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT )!= 0
							AND CWSN.IsActive =1 
							AND CWSN.ClassId BETWEEN 9 AND 12
							AND CWSN.CertificateIssueAuthorityID = 1
							AND (CWSN.TransportationAllowance + 
								 CWSN.BrailleStationeryMaterialAllowance +
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance) != 0 
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
							
							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP 
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE CWSN
								SET CWSN.PaymentStatus = 1
								, CWSN.PaymentResponseDate = GETDATE()
								, CWSN.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnSchemeCWSNDistribution CWSN 
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON CWSN.StudentSamagraId = PP.BeneficiaryId
									and CWSN.AcademicYear = PP.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(CWSN.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
						
						DROP TABLE #tblCWSN_PaymentReady;

					END
			END
				-- ============= END For CWSN STATE (HO / CPI) User =============
			END

		--============================================================================================
		--=========================== CWSN SCHEME DISTRIBUTIOIN 1 TO 8 ==============================
		--============================================================================================
			ELSE  IF (@SchemeCode = 'CWSN1TO8')
			BEGIN
				-- ============= COMMON (HO + District) =============

						DECLARE @CWSN1To8ProcessedStudentsCount int = 0, @CWSN1To8BaneficaryEligiblityCount int = 0;

							SET @NPCIUserId = 'NBE54N9'; -- '0021889'
							SET @NPCIUserName = 'MP CWSN 1 TO 8';
							SET @AgencyCode = 'MP023'
						-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
				-- ============= START For CWSN DISTRICT LEVEL (DPC 1-8) User: OfficeTypeLevelId = 3 =============
				IF(@OfficeTypeLevelId = 3)
				BEGIN
					IF (@ePOSTATUS = 1)
					BEGIN
						-- CALCULATE AVAILABLE BUDGET FOR SCHEME
						SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
													WHERE BUDGET.BudgetRequestStatus = 2 
													AND BUDGET.IsActive = 1
													AND BUDGET.OfficeTypeId = @OfficeTypeId
													AND BUDGET.DistrictId = @DistrictId  -- District filter
													AND BUDGET.SchemeTypeId = @SchemeTypeId
													AND BUDGET.SchemeId = @SchemeId
													AND BUDGET.AcademicYearId = @AcademicYear
											),0)
						 SELECT @CWSN1To8ProcessedStudentsCount = ISNULL( COUNT(BUD.BeneficiaryId),0), @ProcessedBudget = ISNULL(SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)),0) 
												 FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
												 WHERE BUD.SchemeTypeId = @SchemeTypeId
													   AND BUD.SchemeId = @SchemeId
													   AND BUD.AcademicYear = @AcademicYear
													   AND BUD.BaneficiaryCurrentStatus = 1
													   AND BUD.BaneficiaryIsDeleted = 0
													   AND BUD.BaneficiaryIsActive = 1
													   AND BUD.ePaymentReprocessOrderNo = 0
													   AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						;WITH tblReadyForDisbursed AS( 
								SELECT CWSN.StudentSamagraId,							
									CWSN.TransportationAllowance + 
									CWSN.EscortAllowance +
									CWSN.ReaderAllowance + 
									CWSN.StipendAllowance AS TotalAllowance
							FROM TrnSchemeCWSNDistribution CWSN WITH(NOLOCK)
							INNER JOIN MstSchoolRegistration SRD WITH(NOLOCK) ON SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId  -- District filter
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 
							WHERE CWSN.AcademicYear = @AcademicYear
								AND CAST(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT) != 0
								AND CWSN.ClassId BETWEEN 1 AND 8
								AND CWSN.IsActive = 1
								AND CWSN.CertificateIssueAuthorityID = 1
								AND CWSN.VerificationStatusId = 2
								AND CWSN.SanctionStatus = 2
								AND (CWSN.TransportationAllowance + 
										CWSN.EscortAllowance +
										CWSN.ReaderAllowance + 
										CWSN.StipendAllowance) !=0
							AND CWSN.SchemeId = @SchemeId
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
						),
						 CumulativeAllowances AS (
						SELECT 
							StudentSamagraId,
							TotalAllowance,
							SUM(TotalAllowance) OVER (ORDER BY TotalAllowance  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal
						FROM 
							tblReadyForDisbursed
					)
					SELECT 
						StudentSamagraId ,
						TotalAllowance,
						RunningTotal
						INTO #tblCWSN1To8_PaymentReady_Dist
					FROM 
						CumulativeAllowances
					WHERE 
						RunningTotal <= @AvailableBudget

					SELECT 
						@CWSN1To8BaneficaryEligiblityCount = COUNT(StudentSamagraId) ,
						@BaneficaryEligiblityAmount = SUM(TotalAllowance)
					FROM 
						#tblCWSN1To8_PaymentReady_Dist
					WHERE 
						RunningTotal <= @AvailableBudget
	

						SET @RecordCount = 0;
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = (SELECT COUNT(StudentSamagraId) FROM #tblCWSN1To8_PaymentReady_Dist)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL((CWSN.TransportationAllowance + 
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance),0) 
								,CWSN.StudentSamagraId ,RS.StudentNameEng,
								LEFT(CWSN.StudentSamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM TrnSchemeCWSNDistribution CWSN
							INNER JOIN MstSchoolRegistration SRD WITH(NOLOCK) ON SRD.UdiceCode = CWSN.SchoolUdiceCode AND SRD.DistrictId = @DistrictId  -- District filter
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 

							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID AND RS.BANKID != 0
							INNER JOIN #tblCWSN1To8_PaymentReady_Dist PR ON CWSN.StudentSamagraId = PR.StudentSamagraId
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON CWSN.SchemeId = TMP.SchemeId AND CWSN.AcademicYear = TMP.AcademicYear
							WHERE CWSN.AcademicYear = @AcademicYear
							AND CWSN.SchemeId = @SchemeId
							AND CWSN.VerificationStatusId = 2
							AND CWSN.SanctionStatus = 2
							and cast(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT )!= 0
							AND CWSN.IsActive =1 
							AND CWSN.ClassId BETWEEN 1 AND 8
							AND CWSN.CertificateIssueAuthorityID = 1
							AND (CWSN.TransportationAllowance + 
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance) != 0 
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
							
							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP 
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock ,IsForwardToBank ,IsDigitalySingned ,IsAcknowledgementReceived ,IsResponseFileReceived, IsFileForwardForReprocess, GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE CWSN
								SET CWSN.PaymentStatus = 1
								, CWSN.PaymentResponseDate = GETDATE()
								, CWSN.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnSchemeCWSNDistribution CWSN 
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON CWSN.StudentSamagraId = PP.BeneficiaryId
									and CWSN.AcademicYear = PP.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(CWSN.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
						
						DROP TABLE #tblCWSN1To8_PaymentReady_Dist;

					END
				END
				-- ============= END For CWSN DISTRICT LEVEL (DPC 1-8) User =============
				-- ============= START For CWSN STATE (HO / CPI) User =============
				ELSE IF(@OfficeTypeLevelId = 1)  -- HO / State level (Kapil, 2026-12)
				BEGIN
					IF (@ePOSTATUS = 1)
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
						 SELECT @CWSN1To8ProcessedStudentsCount = ISNULL( COUNT(BUD.BeneficiaryId),0), @ProcessedBudget = ISNULL(SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)),0) 
												 FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
												 WHERE BUD.SchemeTypeId = @SchemeTypeId
													   AND BUD.SchemeId = @SchemeId
													   AND BUD.AcademicYear = @AcademicYear
													   AND BUD.BaneficiaryCurrentStatus = 1
													   AND BUD.BaneficiaryIsDeleted = 0
													   AND BUD.BaneficiaryIsActive = 1
													   AND BUD.ePaymentReprocessOrderNo = 0
													   AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						;WITH tblReadyForDisbursed AS( 
								SELECT CWSN.StudentSamagraId,							
									CWSN.TransportationAllowance + 
									CWSN.EscortAllowance +
									CWSN.ReaderAllowance + 
									CWSN.StipendAllowance AS TotalAllowance
							FROM TrnSchemeCWSNDistribution CWSN WITH(NOLOCK)
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 
							WHERE CWSN.AcademicYear = @AcademicYear
								AND CAST(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT) != 0
								AND CWSN.ClassId BETWEEN 1 AND 8
								AND CWSN.IsActive = 1
								AND CWSN.CertificateIssueAuthorityID = 1
								AND CWSN.VerificationStatusId = 2
								AND CWSN.SanctionStatus = 2
								AND (CWSN.TransportationAllowance + 
										CWSN.EscortAllowance +
										CWSN.ReaderAllowance + 
										CWSN.StipendAllowance) !=0
							AND CWSN.SchemeId = @SchemeId
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
						),
						 CumulativeAllowances AS (
						SELECT 
							StudentSamagraId,
							TotalAllowance,
							SUM(TotalAllowance) OVER (ORDER BY TotalAllowance  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal
						FROM 
							tblReadyForDisbursed
					)
					SELECT 
						StudentSamagraId ,
						TotalAllowance,
						RunningTotal
						INTO #tblCWSN1To8_PaymentReady
					FROM 
						CumulativeAllowances
					WHERE 
						RunningTotal <= @AvailableBudget

					SELECT 
						@CWSN1To8BaneficaryEligiblityCount = COUNT(StudentSamagraId) ,
						@BaneficaryEligiblityAmount = SUM(TotalAllowance)
					FROM 
						#tblCWSN1To8_PaymentReady
					WHERE 
						RunningTotal <= @AvailableBudget
	

						SET @RecordCount = 0;
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = (SELECT COUNT(StudentSamagraId) FROM #tblCWSN1To8_PaymentReady)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL((CWSN.TransportationAllowance + 
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance),0) 
								,CWSN.StudentSamagraId ,RS.StudentNameEng,
								LEFT(CWSN.StudentSamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM TrnSchemeCWSNDistribution CWSN
							Inner JOIN MstStudentPromotion MSP ON MSP.SamagraId =CWSN.StudentSamagraId AND MSP.AcademicYear =CWSN.AcademicYear
								AND CWSN.ClassId =Msp.ClassId AND CWSN.SchoolUdiceCode =Msp.SchoolUDISECode AND Msp.CurrentStatus=1
							Inner JOIN RegStudent RS ON MSP.StudentId =RS.StudentId 

							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID AND RS.BANKID != 0
							INNER JOIN #tblCWSN1To8_PaymentReady PR ON CWSN.StudentSamagraId = PR.StudentSamagraId
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON CWSN.SchemeId = TMP.SchemeId AND CWSN.AcademicYear = TMP.AcademicYear
							WHERE CWSN.AcademicYear = @AcademicYear
							AND CWSN.SchemeId = @SchemeId
							AND CWSN.VerificationStatusId = 2
							AND CWSN.SanctionStatus = 2
							and cast(ISNULL(CWSN.StudentSamagraId, 0) AS BIGINT )!= 0
							AND CWSN.IsActive =1 
							AND CWSN.ClassId BETWEEN 1 AND 8
							AND CWSN.CertificateIssueAuthorityID = 1
							AND (CWSN.TransportationAllowance + 
								 CWSN.EscortAllowance +
								 CWSN.ReaderAllowance + 
								 CWSN.StipendAllowance) != 0 
							AND RS.StudentNameEng NOT LIKE '%?%'
							AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
							AND ISNULL(RS.BankId,0) != 0
							AND LEN(LTRIM(RTRIM(RS.AccountNo))) >= 10
							AND LEN(LTRIM(RTRIM(RS.IfscCode))) >= 11
							AND isnull(CWSN.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId  = CWSN.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM tblInvalidStudentData INVALID  with(nolock) WHERE INVALID.SamagraId = CWSN.StudentSamagraId AND  CAST(ISNULL(INVALID.SamagraId,0) AS INT) != 0 )
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) WHERE  BEN.BeneficiaryId = CWSN.StudentSamagraId AND
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId 
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1)  
							
							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP 
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock ,IsForwardToBank ,IsDigitalySingned ,IsAcknowledgementReceived ,IsResponseFileReceived, IsFileForwardForReprocess, GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE CWSN
								SET CWSN.PaymentStatus = 1
								, CWSN.PaymentResponseDate = GETDATE()
								, CWSN.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnSchemeCWSNDistribution CWSN 
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON CWSN.StudentSamagraId = PP.BeneficiaryId
									and CWSN.AcademicYear = PP.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(CWSN.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
						
						DROP TABLE #tblCWSN1To8_PaymentReady;

					END
				END
				-- ============= END For CWSN STATE (HO / CPI) User =============
			END
		
		--============================================================================================
		--=========================== APJ ABDUL KALAM AZAD ==============================
		--============================================================================================
			ELSE IF (@SchemeCode = 'ApjKalam')
			BEGIN
							SET @NPCIUserId = '0021889';
							SET @NPCIUserName = 'MPAPJ KALAM SCHEME';
							SET @AgencyCode = 'MP002';

							-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
					IF (@ePOSTATUS = 1)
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
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						SET @BaneficaryEligiblityAmount = isnull((SELECT SS.Amount FROM MstSSSpecialScheme SS 
															INNER JOIN MstYear AY on SS.AcademicYear = AY.AcademicYear
															WHERE SS.SpecialSchemeId =  @SchemeId
															AND AY.YearNo = @AcademicYear 
															AND @SchemeTypeId = 2),0)
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = CAST (@AvailableBudget/@BaneficaryEligiblityAmount AS INT)
						END
			
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END

							INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
								AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
								,BeneficiaryRefrenceNo 
								,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
								,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
								,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
								,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
								,GeneratedByLoginId
							)
							SELECT  TOP (@RecordCount)
								@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
								,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
								'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
								ISNULL(@SchemEligiblityAmount,0) ,APJ.StudentSamagraId ,RS.StudentNameEng,
								LEFT(RS.SamagraId, 100),RS.IfscCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
								,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
							FROM TrnSchemeApjAbdulKalam APJ  
							INNER JOIN RegStudent RS WITH(NOLOCK) ON APJ.StudentSamagraId = RS.SamagraId and RS.SAMAGRAID != '000000000' --AND RS.IsActive = 1
							INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BANKID= MB.BANKID
							INNER JOIN #TEMP TMP WITH(NOLOCK) ON APJ.SchemeId = TMP.SchemeId AND APJ.AcademicYearid = TMP.AcademicYear
							WHERE APJ.AcademicYearid = @AcademicYear
							AND APJ.SchemeId = @SchemeId
							AND APJ.StatusId = 2
							AND APJ.IsActive = 1
							AND CAST(APJ.StudentSamagraId AS bigint) != 0
							-- VALIDATE ACCOUNT DETAILS
							AND ISNULL(RS.AccountNo,'NA') != 'NA'
							AND LEN(RS.AccountNo) > 8
							AND ISNULL(RS.IfscCode,'NA')  != 'NA'
							AND ISNULL(RS.BankId,0) != 0
							AND isnull(APJ.PaymentStatus,0) = 0
							AND NOT EXISTS (SELECT 1 FROM RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) WHERE DUPACC.SamagraId = APJ.StudentSamagraId AND CAST(ISNULL(DUPACC.SamagraId,0) AS INT) != 0)
							AND NOT EXISTS (SELECT 1 FROM TrnMissionOneClickBeneficiaryePaymentProcess BEN with(nolock)  WHERE 
											BEN.AcademicYear = @AcademicYear AND BEN.SchemeId = @SchemeId AND  APJ.StudentSamagraId  = BEN.BeneficiaryId
											AND BEN.SchemeTypeId = @SchemeTypeId AND BEN.BaneficiaryCurrentStatus = 1 AND APJ.AcademicYearid = BEN.AcademicYear)  

							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess  PP  
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE APJ
								SET APJ.PaymentStatus = 1
								, APJ.PaymentResponseDate = GETDATE()
								, APJ.PaymentFileName = TMP.ePOFileName
								FROM 
									TrnSchemeApjAbdulKalam APJ  
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON APJ.StudentSamagraId = PP.BeneficiaryId
																									and APJ.AcademicYearid = PP.AcademicYear
																									AND APJ.SchemeId = PP.SchemeId
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(APJ.PaymentStatus,0) = 0



								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.BankAccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT(SS.SpecialSchemeEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,MD.DistrictNameEng AS [DISTRICT]
									,'' AS EMAIL
									,SS.BankIFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,MS.StateNameEng AS [STATE]

								FROM MstSSSpecialScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									MstState MS WITH (NOLOCK) ON SS.BankStateId = MS.StateId
								LEFT JOIN 
									MstDistricts MD WITH (NOLOCK) ON SS.BankDistrictId = MD.DistrictId
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SpecialSchemeId = TMP.SchemeId
			
								WHERE 
									SS.SpecialSchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

								-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
					END
			END
			
			DROP TABLE #StudentClassesEligible;
		COMMIT TRANSACTION;

		END
		ELSE 
		-- =============== DEPARTMENTAL SCHEME ===============
		IF(@SchemeTypeId = 1)
		BEGIN
			-- SET SCHEME DETAILS
			SELECT
				@SchemeCode = SS.SchemeCode,
				@SchemeName = SS.SchemeNameEng,
				@EPaymentByOfficeTypeLevelId = EPaymentByOfficeTypeLevelId
			FROM MstScheme SS  WITH(NOLOCK) 
			INNER JOIN MstYear MY WITH(NOLOCK) ON SS.AcademicYear = MY.AcademicYear
			WHERE SS.SchemeId = @SchemeId AND MY.YearNo = @AcademicYear

		--===========================================================================
		--========================== ALL DEPARTMENTAL SCHEME ===========================
		--===========================================================================
	
							SET @NPCIUserId = '0021889';
							SET @NPCIUserName = 'MP Scholarship - '+ @SchemeCode +' '+ @SchemeName;
							SET @AgencyCode = 'MP002';

							-- INSERT INTO  TEMP TABLE TO STORE EPO Number AND FILE NAME
							INSERT INTO #TEMP (StatusCode, StatusMessage, ePOFileName, ePaymentNumber, ePaymentReprocessNumber, 
								EpoReferenceNo,SchemeId,SchemeTypeId,AcademicYear, ePOPaymentFileSrNo)
							EXEC Usp_MstMissionOneClickGenerateEPOFileName 
								@SchemeId = @SchemeId,
								@SchemeTypeId = @SchemeTypeId,
								@AcademicYear = @AcademicYear,
								@AgencyCode = @AgencyCode,
								@RequestType = 'New',
								@ePaymentOrderNo = 0

					SELECT  @ePOSTATUS = StatusCode , @ePOMsg = StatusMessage  FROM #TEMP
					IF (@ePOSTATUS = 1)
					BEGIN

						-- CALCULATE AVAILABLE BUDGET FOR SCHEME
						IF(@EPaymentByOfficeTypeLevelId = 1) -- STATE LEVEL
						BEGIN
							SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
														WHERE BUDGET.BudgetRequestStatus = 2 
														AND BUDGET.IsActive = 1
														AND BUDGET.OfficeTypeId = @OfficeTypeId
														AND BUDGET.SchemeTypeId = @SchemeTypeId
														AND BUDGET.SchemeId = @SchemeId
														AND BUDGET.AcademicYearId = @AcademicYear
												),0)
						END
						ELSE IF(@EPaymentByOfficeTypeLevelId = 3) -- DISTRICT LEVEL
						BEGIN
							SET @TotalBudget = isnull((SELECT SUM(ISNULL(BUDGET.TotalBudgetRequested,0)) FROM TrnMissionOneClickBudgetAllocation BUDGET  with(nolock)
														WHERE BUDGET.BudgetRequestStatus = 2 
														AND BUDGET.IsActive = 1
														AND BUDGET.OfficeTypeId = @OfficeTypeId
														AND BUDGET.SchemeTypeId = @SchemeTypeId
														AND BUDGET.DistrictId = @DistrictId
														AND BUDGET.SchemeId = @SchemeId
														AND BUDGET.AcademicYearId = @AcademicYear
							),0)
						END
					
						SELECT @ProcessedStudentsCount = ISNULL( COUNT(BUD.BeneficiaryId),0), @ProcessedBudget = ISNULL(SUM(ISNULL(BUD.BeneficiaryCreditAmount,0)),0) 
												 FROM TrnMissionOneClickBeneficiaryePaymentProcess BUD  with(nolock)
												 WHERE BUD.SchemeTypeId = @SchemeTypeId
													   AND BUD.SchemeId = @SchemeId
													   AND BUD.AcademicYear = @AcademicYear
													   AND BUD.BaneficiaryCurrentStatus = 1
													   AND BUD.BaneficiaryIsDeleted = 0
													   AND BUD.BaneficiaryIsActive = 1
													   AND BUD.ePaymentReprocessOrderNo = 0
													   AND BUD.ePOGenerateByOfficeCode = @GeneratedByOffice
						SET @AvailableBudget = isnull((@TotalBudget - @ProcessedBudget),0)

						--===========================================================
						--================ START CREATE TEMP TABLE ==================
						--===========================================================

						CREATE TABLE #tblInvalidData (
							StudentSamagraId VARCHAR(10) PRIMARY KEY NOT NULL
						)

						CREATE INDEX IX_StudentSamagraId ON #tblInvalidData (StudentSamagraId)

						CREATE TABLE #tblDepScheme_PaymentReady(
							StudentSamagraId VARCHAR(10) PRIMARY KEY NOT NULL,
							TotalAllowance DECIMAL(18,2) NOT NULL,
							RunningTotal DECIMAL(18,2) NOT NULL
						)

						CREATE INDEX IX_RunningTotal ON #tblDepScheme_PaymentReady (RunningTotal) 
							INCLUDE ([TotalAllowance], [StudentSamagraId])
						--===========================================================
						--================= END CREATE TEMP TABLE ===================
						--===========================================================				

						INSERT INTO #tblInvalidData (StudentSamagraId)
						SELECT  StudentSamagraId FROM (
							SELECT
								DUPACC.SamagraId  AS StudentSamagraId
							FROM 
								RegStudentDuplicateBankAccountDetails DUPACC  with(nolock) 
							WHERE 
								CAST(ISNULL(DUPACC.SamagraId,0) AS bigint) != 0

							UNION

							SELECT 
								RS.SamagraId AS StudentSamagraId
							FROM 
								RegStudent RS  with(nolock) 
							WHERE
								RS.StudentNameEng LIKE '%?%' AND 
								CAST(ISNULL(RS.SamagraId,0) AS bigint) != 0 
							
							UNION
								
							SELECT 
								DISTINCT
								BEN.BeneficiaryId AS StudentSamagraId
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess BEN   with(nolock) 
							WHERE 
								BEN.AcademicYear = @AcademicYear 
								AND BEN.SchemeId = @SchemeId 
								AND BEN.SchemeTypeId = @SchemeTypeId 
								AND BEN.BaneficiaryCurrentStatus = 1  
								AND BEN.ePaymentReprocessOrderNo = 0
						) AS studentInvalid;

					IF(@EPaymentByOfficeTypeLevelId = 1) -- STATE LEVEL
					BEGIN
							WITH tblReadyForDisbursed AS( 
							SELECT DepScheme.SamagraId AS StudentSamagraId,							
								DepScheme.Amount AS TotalAllowance
							FROM 
								TrnSchemeSanctionStatus DepScheme WITH(NOLOCK)
							INNER JOIN 
								MstScheme MS WITH(NOLOCK) ON MS.SchemeCode = DepScheme.SchemeCode 
															AND MS.SchemeId = DepScheme.SchemeId
															AND DepScheme.AcademicYearId = @AcademicYear
															AND DepScheme.AcademicYear = MS.AcademicYear 
							INNER JOIN
								MstYear MY WITH(NOLOCK) ON MS.AcademicYear = MY.AcademicYear
							INNER JOIN 
								RegStudent RS WITH(NOLOCK) ON DepScheme.StudentId = RS.StudentId AND RS.SamagraId = DepScheme.SamagraId AND RS.IsActive = 1
							WHERE 
									CAST(DepScheme.SamagraId AS bigint )!= 0
								AND DepScheme.SchemeId = @SchemeId
								AND DepScheme.IsActive = 1
								AND MY.YearNo = @AcademicYear
								AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
								AND ISNULL(RS.BankId,0) != 0
								AND isnull(DepScheme.PaymentStatusId,0) = 0
								AND NOT EXISTS (SELECT 1 FROM #tblInvalidData Invalid WITH (NOLOCK) WHERE DepScheme.SamagraId = Invalid.StudentSamagraId)
								),
									CumulativeAllowances AS (	
								SELECT 
									StudentSamagraId,
									TotalAllowance,
									SUM(TotalAllowance) OVER (ORDER BY TotalAllowance  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal
								FROM 
									tblReadyForDisbursed
							)

							INSERT INTO #tblDepScheme_PaymentReady
								(StudentSamagraId ,
								TotalAllowance,
								RunningTotal)
							SELECT 
								StudentSamagraId ,
								TotalAllowance,
								RunningTotal
							FROM 
								CumulativeAllowances WITH(NOLOCK)
							WHERE 
								RunningTotal <= @AvailableBudget

								
					END
					ELSE IF(@EPaymentByOfficeTypeLevelId = 3) -- DISTRICT LEVEL
					BEGIN
							WITH tblReadyForDisbursed AS( 
								SELECT DepScheme.SamagraId AS StudentSamagraId,							
									DepScheme.Amount AS TotalAllowance
								FROM 
									TrnSchemeSanctionStatus DepScheme WITH(NOLOCK)
								INNER JOIN 
									MstScheme MS WITH(NOLOCK) ON MS.SchemeCode = DepScheme.SchemeCode 
																AND MS.SchemeId = DepScheme.SchemeId
																AND DepScheme.AcademicYearId = @AcademicYear
																AND DepScheme.AcademicYear = MS.AcademicYear
								INNER JOIN 
									MstStudentPromotion MSP WITH(NOLOCK) ON DepScheme.AcademicYearId = MSP.AcademicYear AND DepScheme.StudentId = MSP.StudentId AND MSP.CurrentStatus = 1
								INNER JOIN 
									MstSchoolRegistration SR WITH(NOLOCK) ON MSP.SchoolUDISECode =  SR.UdiceCode AND SR.IsActive = 1 AND SR.DistrictId = @DistrictId
								INNER JOIN
									MstYear MY WITH(NOLOCK) ON MS.AcademicYear = MY.AcademicYear
								INNER JOIN 
									RegStudent RS WITH(NOLOCK) ON DepScheme.StudentId = RS.StudentId AND RS.SamagraId = DepScheme.SamagraId AND RS.IsActive = 1
								WHERE 
										CAST(DepScheme.SamagraId AS bigint )!= 0
									AND DepScheme.SchemeId = @SchemeId
									AND DepScheme.IsActive = 1
									AND MY.YearNo = @AcademicYear
									AND SR.DistrictId = @DistrictId
									AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'')	!= ''
									AND ISNULL(RS.BankId,0) != 0
									AND isnull(DepScheme.PaymentStatusId,0) = 0
									AND NOT EXISTS (SELECT 1 FROM #tblInvalidData Invalid WITH (NOLOCK) WHERE DepScheme.SamagraId = Invalid.StudentSamagraId)
									),
								CumulativeAllowances AS (	
									SELECT 
										StudentSamagraId,
										TotalAllowance,
										SUM(TotalAllowance) OVER (ORDER BY TotalAllowance  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS RunningTotal
									FROM 
										tblReadyForDisbursed
								)

							INSERT INTO #tblDepScheme_PaymentReady
								(StudentSamagraId ,
								TotalAllowance,
								RunningTotal)
							SELECT 
								StudentSamagraId ,
								TotalAllowance,
								RunningTotal
							FROM 
								CumulativeAllowances WITH(NOLOCK)
							WHERE 
								RunningTotal <= @AvailableBudget
					END
						
					SELECT 
						@BaneficaryEligiblityCount = COUNT(StudentSamagraId) ,
						@BaneficaryEligiblityAmount = SUM(TotalAllowance)
					FROM 
						#tblDepScheme_PaymentReady WITH(NOLOCK)
					WHERE 
						RunningTotal <= @AvailableBudget

					SET @RecordCount = 0;
						
						IF (@AvailableBudget >= @BaneficaryEligiblityAmount)
						BEGIN
							SET @RecordCount = (SELECT COUNT(StudentSamagraId) FROM #tblDepScheme_PaymentReady WITH(NOLOCK))
						END
						
						IF(@RecordCount > 0)
						BEGIN
							IF(@RecordCount > 99000)
							BEGIN
								SET @RecordCount = 99000
							END
							BEGIN TRANSACTION;

							IF(@EPaymentByOfficeTypeLevelId = 1) -- STATE LEVEL
							BEGIN
								INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
									AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
									,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
									,BeneficiaryRefrenceNo 
									,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
									,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
									,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
									,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
									,GeneratedByLoginId
								)
								SELECT  TOP (@RecordCount)
									@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
									,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
									'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
									ISNULL(DepScheme.Amount,0) ,DepScheme.SamagraId ,RS.StudentNameEng,
									LEFT(DepScheme.SamagraId, 100),RS.IFSCCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
									,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
									,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
								FROM TrnSchemeSanctionStatus DepScheme WITH(NOLOCK)
								INNER JOIN MstScheme MS WITH(NOLOCK) ON MS.SchemeCode = DepScheme.SchemeCode 
																		AND MS.SchemeId = DepScheme.SchemeId 
																		AND DepScheme.AcademicYearId = @AcademicYear
																		AND DepScheme.AcademicYear = MS.AcademicYear
								INNER JOIN RegStudent RS WITH(NOLOCK) ON DepScheme.StudentId = RS.StudentId AND RS.SamagraId = DepScheme.SamagraId AND RS.IsActive = 1
								INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BankId= MB.BANKID AND RS.BankId != 0
								INNER JOIN #tblDepScheme_PaymentReady PR ON DepScheme.SamagraId = PR.StudentSamagraId
								INNER JOIN MstYear MY WITH(NOLOCK) ON MS.AcademicYear = MY.AcademicYear
								INNER JOIN #TEMP TMP WITH(NOLOCK) ON DepScheme.SchemeId = TMP.SchemeId AND MY.YearNo = TMP.AcademicYear
								WHERE 
									 MY.YearNo = @AcademicYear
									AND CAST(DepScheme.SamagraId AS bigint )!= 0
									AND DepScheme.SchemeId = @SchemeId
									AND DepScheme.AcademicYearId = @AcademicYear
									AND DepScheme.IsActive = 1
									AND DepScheme.Amount >= ms.BankMinAmt
									AND DepScheme.Amount <= ms.BankMaxAmt
									AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
									AND ISNULL(RS.BankId,0) != 0
									AND isnull(DepScheme.PaymentStatusId,0) = 0
									AND NOT EXISTS (SELECT 1 FROM #tblInvalidData Invalid WITH (NOLOCK) WHERE DepScheme.SamagraId = Invalid.StudentSamagraId)
							END
							ELSE IF(@EPaymentByOfficeTypeLevelId = 3) -- DISTRICT LEVEL
							BEGIN
								INSERT INTO TrnMissionOneClickBeneficiaryePaymentProcess (
									AcademicYear ,SchemeTypeId ,SchemeId ,ePaymentOrderNo ,ePaymentReprocessOrderNo
									,PaymentProcessByEPOFileName ,ePOGenerateByOfficeCode,ePaymentOrderRefrenceNo 
									,BeneficiaryRefrenceNo 
									,BeneficiaryCreditAmount ,BeneficiaryId ,BeneficiaryName 
									,BeneficiaryAddress ,BankIFSCCode ,BankName ,BankAccountNo ,NPCIUserId ,NPCIUserName
									,SchemeCode ,PaymentMode ,Narration ,BaneficiaryIsActive, BaneficiaryCurrentStatus 
									,CreatedOn ,CreatedByOffice ,CreatedByIP ,PaymentStatusId ,PaymentStatusOn,BaneficiaryIsDeleted
									,GeneratedByLoginId
								)
								SELECT  TOP (@RecordCount)
									@AcademicYear, @SchemeTypeId,@SchemeId , TMP.ePaymentNumber ,TMP.ePaymentReprocessNumber 
									,TMP.ePOFileName ,@GeneratedByOffice, TMP.EpoReferenceNo ,
									'S' + TMP.EpoReferenceNo + RIGHT('00000' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS VARCHAR(5)), 5) + 'E' ,
									ISNULL(DepScheme.Amount,0) ,DepScheme.SamagraId ,RS.StudentNameEng,
									LEFT(DepScheme.SamagraId, 100),RS.IFSCCode, MB.BankName ,RS.AccountNo ,@NPCIUserId ,@NPCIUserName 
									,@SchemeCode ,'A' , @SchemeName +' Payment' ,1, 1
									,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP ,1 ,GETDATE(),0,@GeneratedByLoginId
								FROM TrnSchemeSanctionStatus DepScheme WITH(NOLOCK)
								INNER JOIN MstScheme MS WITH(NOLOCK) ON MS.SchemeCode = DepScheme.SchemeCode 
																		AND MS.SchemeId = DepScheme.SchemeId 
																		AND DepScheme.AcademicYearId = @AcademicYear
																		AND DepScheme.AcademicYear = MS.AcademicYear
								INNER JOIN MstStudentPromotion MSP WITH(NOLOCK) ON DepScheme.AcademicYearId = MSP.AcademicYear 
																		AND DepScheme.StudentId = MSP.StudentId 
																		AND MSP.CurrentStatus = 1
								INNER JOIN MstSchoolRegistration SR WITH(NOLOCK) ON MSP.SchoolUDISECode = SR.UdiceCode 
																		AND SR.IsActive = 1 
																		AND SR.DistrictId = @DistrictId
								INNER JOIN RegStudent RS WITH(NOLOCK) ON DepScheme.StudentId = RS.StudentId AND RS.SamagraId = DepScheme.SamagraId AND RS.IsActive = 1
								INNER JOIN MstBank MB  WITH(NOLOCK) ON RS.BankId= MB.BANKID AND RS.BankId != 0
								INNER JOIN #tblDepScheme_PaymentReady PR ON DepScheme.SamagraId = PR.StudentSamagraId
								INNER JOIN MstYear MY WITH(NOLOCK) ON MS.AcademicYear = MY.AcademicYear
								INNER JOIN #TEMP TMP WITH(NOLOCK) ON DepScheme.SchemeId = TMP.SchemeId AND MY.YearNo = TMP.AcademicYear
								WHERE 
									 MY.YearNo = @AcademicYear
									AND SR.DistrictId = @DistrictId
									AND CAST(DepScheme.SamagraId AS bigint )!= 0
									AND DepScheme.SchemeId = @SchemeId
									AND DepScheme.AcademicYearId = @AcademicYear
									AND DepScheme.IsActive = 1
									AND DepScheme.Amount >= ms.BankMinAmt
									AND DepScheme.Amount <= ms.BankMaxAmt
									AND ISNULL(LTRIM(RTRIM(RS.AccountNo)),'') != ''
									AND ISNULL(RS.BankId,0) != 0
									AND isnull(DepScheme.PaymentStatusId,0) = 0
									AND NOT EXISTS (SELECT 1 FROM #tblInvalidData Invalid WITH (NOLOCK) WHERE DepScheme.SamagraId = Invalid.StudentSamagraId)
							END
							-- SET BANIFICIARY COUNT AND AMOUNT
							SELECT 
								@TotalBenficiaryCount = ISNULL(COUNT(PP.PaymentProcessId),0),
								@TotalBeneficiaryAmount = ISNULL(SUM(PP.BeneficiaryCreditAmount),0)
							FROM 
								TrnMissionOneClickBeneficiaryePaymentProcess PP with(nolock)
								INNER JOIN #TEMP TMP 
								ON PP.AcademicYear = TMP.AcademicYear 
								AND PP.SchemeId = TMP.SchemeId 
								AND PP.SchemeTypeId = TMP.SchemeTypeId
								AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
								AND PP.BaneficiaryCurrentStatus = 1
							IF(@TotalBenficiaryCount = 0)
							BEGIN
								SELECT CAST(0 AS BIT) AS ResponseStatus, 'Student Not Found!' AS ResponseMsg, @ePOMsg as EmpFileMsg
								END
							ELSE
							BEGIN
								-- ADD EPO DATA 
								INSERT INTO TrnMissionOneClickEPaymentOrder(
								SchemeTypeId ,SchemeId ,AcademicYear ,ePOGenerateByOfficeCode ,ePaymentOrderNo ,ePaymentReprocessOrderNo
								,ePOPaymentFileSrNo ,ePaymentFileName ,ePOAmount ,ePOBeneficiaryCount ,AgencyCode ,ePOIsActive ,
								OrderGeneratedOn ,OrderGeneratedByOfficeCode ,OrderGeneratedByIP ,ePOIsDeleted
								,ePOIsLock,IsForwardToBank,IsDigitalySingned,IsAcknowledgementReceived,IsResponseFileReceived,IsFileForwardForReprocess,
								GeneratedByLoginId)

								SELECT @SchemeTypeId ,@SchemeId ,@AcademicYear ,@GeneratedByOffice, TMP.ePaymentNumber  ,TMP.ePaymentReprocessNumber
								,TMP.ePOPaymentFileSrNo ,TMP.ePOFileName ,@TotalBeneficiaryAmount ,@TotalBenficiaryCount ,@AgencyCode ,1
								,GETDATE() ,@GeneratedByOffice ,@GeneratedByIP , 0,0,0,0,0,0,0,@GeneratedByLoginId FROM #TEMP TMP

								-- update Records into Student Table
								UPDATE DepScheme
								SET DepScheme.PaymentStatusId = 1
								, DepScheme.PaymentResponseDate = GETDATE()
								, DepScheme.BeneficiaryePOProcessId = pp.PaymentProcessId
								, DepScheme.PaymentFileName = TMP.ePOFileName
								, DepScheme.CurrentPaymentAccountNo = PP.BankAccountNo
								, DepScheme.CurrentPaymentIfscCode = PP.BankIFSCCode
								FROM 
									TrnSchemeSanctionStatus  DepScheme 
								INNER JOIN
									TrnMissionOneClickBeneficiaryePaymentProcess PP  with(nolock) ON
														DepScheme.SamagraId = PP.BeneficiaryId 
														AND DepScheme.SchemeId = PP.SchemeId
														and depscheme.AcademicYearId = pp.AcademicYear
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
									AND ISNULL(DepScheme.PaymentStatusId,0) = 0

								-- SELECT FINAL STATUS 
								SELECT CAST(1 AS BIT) AS ResponseStatus, 'Data found Successfully!' AS ResponseMsg, @ePOMsg as EmpFileMsg
				
							END
							COMMIT TRANSACTION;

							IF(@TotalBenficiaryCount != 0)
							BEGIN
									-- SELECT DEBITOR DATA
								SELECT
									TMP.StatusCode AS FileGenerateStatus
									,TMP.EpoReferenceNo 
									,TMP.ePaymentNumber
									,TMP.ePaymentReprocessNumber
									,TMP.ePOFileName
									,MB.BankName AS [BANK_NAME] 
									,SS.AccountNo AS [ACCOUNT_DEBIT]
									,@TotalBenficiaryCount AS [CREDIT_COUNT]
									,CAST((ISNULL(@TotalBeneficiaryAmount,0) * 100) AS BIGINT) AS [DEBIT_AMOUNT] -- ( [DEBIT_AMOUNT] IN PAISA (RS * 100))
									,LEFT('MP Scholarship - '+ SS.SchemeCode+' - '+ SS.SchemeNameEng +' Payment', 50) AS [DEBIT_NARRATION]
									,TMP.ePOFileName AS [DEBIT_REFERENCE]
									,'BHOPAL' AS [DISTRICT]
									,'' AS EMAIL
									,IFSC.IFSCCode AS [IFSC_CODE_DEBIT]
									,REPLACE(CONVERT(VARCHAR(10), GETDATE(), 103), '/', '') AS  [TRAN_DATE]
									,'Madhya Pradesh' AS [STATE]

								FROM MstScheme SS  WITH(NOLOCK)
								INNER JOIN 
									MstBank MB WITH (NOLOCK) ON SS.BankId = MB.BankId
								INNER JOIN 
									MstIFCSCode IFSC WITH (NOLOCK) ON SS.IFSCCodeId = IFSC.IFCSCodeId
								INNER JOIN 
									MstYear MY WITH (NOLOCK) ON SS.AcademicYear = MY.AcademicYear
								LEFT JOIN 
									#TEMP TMP WITH (NOLOCK) ON SS.SchemeId = TMP.SchemeId
								WHERE 
									SS.SchemeId = @SchemeId
									AND MY.YearNo = @AcademicYear

							-- SELECT CREDITOR DATA
								SELECT 
					
									PP.BankAccountNo [ACCOUNT_CREDIT],
									PP.BeneficiaryAddress AS [ADDRESS],
									CONVERT(BIGINT,(PP.BeneficiaryCreditAmount * 100)) AS [CREDIT_AMOUNT], -- IN PAISA  (RS *100)
									PP.BeneficiaryRefrenceNo AS [CREDIT_REFERENCE],
									PP.BankIFSCCode AS [IFSC_CODE_CREDIT],
									PP.BeneficiaryName AS [NAME],
									PP.PaymentMode AS [PAYMENT_MODE],
									LEFT(PP.Narration,50) AS [NARRATION],
									PP.NPCIUserId AS [NPCI_USER_ID],
									PP.NPCIUserName AS [NPCI_USER_NAME],
									PP.BankName AS [CREDIT_BANK_NAME], 
									PP.SchemeCode AS [SCHEME_CODE]
								FROM 
									TrnMissionOneClickBeneficiaryePaymentProcess PP WITH(NOLOCK)
								INNER JOIN #TEMP TMP 
									ON PP.AcademicYear = TMP.AcademicYear 
									AND PP.SchemeId = TMP.SchemeId 
									AND PP.SchemeTypeId = TMP.SchemeTypeId
									AND PP.PaymentProcessByEPOFileName = TMP.ePOFileName
									AND PP.BaneficiaryCurrentStatus = 1
							END
						END
						ELSE
						BEGIN
							SET @ResponseStatus = 0;
							SET @ResponseMsg = 'Budget or Student Not Available!'

							SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
						END
						
						DROP TABLE #tblInvalidData, #tblDepScheme_PaymentReady;

					END
		END

		DROP TABLE #TEMP;
	END TRY
	BEGIN CATCH
			ROLLBACK TRANSACTION
			SET @ResponseStatus = 0;
			SET @ResponseMsg = ERROR_MESSAGE();
			SELECT @ResponseStatus AS ResponseStatus, @ResponseMsg AS ResponseMsg, @ePOMsg as EmpFileMsg
	END CATCH

END
--===================================================	
