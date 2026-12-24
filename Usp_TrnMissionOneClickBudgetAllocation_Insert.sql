USE [SchoolEducationPortal3.0_PS_11_09_26]
GO
/****** Object:  StoredProcedure [dbo].[Usp_TrnMissionOneClickBudgetAllocation_Insert]    Script Date: 22-12-2026 17:52:21 ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

ALTER PROC [dbo].[Usp_TrnMissionOneClickBudgetAllocation_Insert]
@AcademicYearId INT ,
@SchemeTypeId INT ,
@SchemeId INT ,
@DistrictId INT ,
@OfficeTypeId INT ,
@TotalEligibleStudents INT ,
@TotalBudgetAsPerEligiblity DECIMAL(18,2) ,
@TotalBudgetAlreadyAlloted DECIMAL(18,2) ,
@TotalBudgetRequested  DECIMAL(18,2) ,
@RequestedByOfficeCode Varchar(12) ,
@RequestedByIP Varchar(50),
@RequestedByLoginId Varchar(50),
@OfficeTypeLevelId INT  -- CWSN district level (Kapil, 2026-12): 3 = District, else HO
AS
BEGIN
	DECLARE @Status VARCHAR(10) = '', @Message Varchar(250) = '';
	-- 1. Create a table to Store data of Usp_BudgetAllocation_BudgetGet
    DECLARE @BudgetData TABLE (
        TotalEligibleStudents INT,
        TotalBudgetAsPerEligiblity DECIMAL(18,2),
        TotalBudgetAlreadyAlloted DECIMAL(18,2),
        TotalBudgetToBeRequired DECIMAL(18,2)
    );

    -- 2. Save data in table Veriable
    INSERT INTO @BudgetData (
        TotalEligibleStudents,
        TotalBudgetAsPerEligiblity,
        TotalBudgetAlreadyAlloted,
        TotalBudgetToBeRequired
    )
    EXEC Usp_TrnMissionOneClickBudgetAllocation_BudgetGet
        @AcademicYearId    = @AcademicYearId,
        @SchemeTypeId      = @SchemeTypeId,
        @SchemeId          = @SchemeId,
        @DistrictId        = @DistrictId,
        @OfficeTypeId      = @OfficeTypeId,
        @OfficeTypeLevelId = @OfficeTypeLevelId;  -- was 0 (Kapil, 2026-12)
	-- 3. Brake into value Varivables
    DECLARE @DB_EligibleStudents INT,
            @DB_BudgetAsPerEligiblity DECIMAL(18,2),
            @DB_BudgetAlreadyAlloted DECIMAL(18,2),
            @DB_BudgetToBeRequired DECIMAL(18,2);

    SELECT TOP 1
        @DB_EligibleStudents       = ISNULL(TotalEligibleStudents, 0),
        @DB_BudgetAsPerEligiblity  = ISNULL(TotalBudgetAsPerEligiblity, 0),
        @DB_BudgetAlreadyAlloted   = ISNULL(TotalBudgetAlreadyAlloted, 0),
        @DB_BudgetToBeRequired     = ISNULL(TotalBudgetToBeRequired, 0)
    FROM @BudgetData;

    -- 4. Validation Checks
    -- Check A: eligible students
    IF NOT EXISTS (SELECT 1 FROM @BudgetData) OR @DB_EligibleStudents = 0
    BEGIN
         SET @Status = 'Error';
		 SET @Message =  'No eligible students or budget data found for the selected criteria.';       
    END

    -- Check B: Requested budget must be greater than zero
    ELSE IF ISNULL(@TotalBudgetRequested, 0) <= 0
    BEGIN
		SET @Status = 'Error';
		SET @Message =  'Requested budget must be greater than 0.';         
    END

    -- Check C: Requested budget cannot exceed the remaining required budget
    ELSE IF @TotalBudgetRequested > @DB_BudgetToBeRequired
    BEGIN
		SET @Status = 'Error';
		SET @Message =  'Requested budget (' + CAST(@TotalBudgetRequested AS VARCHAR(50)) + 
               ') cannot exceed the required budget (' + CAST(@DB_BudgetToBeRequired AS VARCHAR(50)) + ').';            
    END

    -- Check D: Prevent frontend Data tampering
    ELSE IF (@TotalEligibleStudents <> @DB_EligibleStudents)
       OR (@TotalBudgetAsPerEligiblity <> @DB_BudgetAsPerEligiblity)
       OR (@TotalBudgetAlreadyAlloted <> @DB_BudgetAlreadyAlloted)
    BEGIN
		SET @Status = 'Error';
		SET @Message =  'Data mismatch detected. Please refresh the page and try again.'
    END

    -- 5. All  validations passed — proceed with Main Qury
	ELSE
	BEGIN
		BEGIN TRY
			DECLARE @AvailableCentralizedBudget decimal = 0, @PaymentByOfficeTypeLevelId smallint = 0;
			IF(@SchemeTypeId = 1) --Departmental Scheme
			BEGIN
				SELECT @PaymentByOfficeTypeLevelId = SS.EPaymentByOfficeTypeLevelId FROM MstScheme SS
				INNER JOIN MstYear MY ON SS.AcademicYear = MY.AcademicYear
				WHERE SS.SchemeTypeId = @SchemeTypeId and SS.SchemeId = @SchemeId and MY.YearNo = @AcademicYearId

				IF(@PaymentByOfficeTypeLevelId = 3) -- District Level
				BEGIN				
					SET @AvailableCentralizedBudget =(SELECT [dbo].[Fn_TrnMissionOneClick_GetCurrentlyAvailableBudget](@AcademicYearId, @SchemeTypeId, @SchemeId))
					IF(@AvailableCentralizedBudget = 0)
						BEGIN
							SET @Status = 'Error';
							SET @Message = 'No budget is currently available for this scheme. Please wait until the State Government releases additional funds.';
							
							SELECT @Status AS [Status] ,@Message as [Message]
							Return;
						END
					ELSE IF(@AvailableCentralizedBudget < @TotalBudgetRequested)
						BEGIN
							SET @Status = 'Error';
							SET @Message = 'Insufficient budget. Required budget: '
								 + FORMAT(@TotalBudgetRequested, 'N2')
								 + ' INR, Available budget: '
								 + FORMAT(@AvailableCentralizedBudget, 'N2')
								 + ' INR. You can raise a request of up to '
								 + FORMAT(@AvailableCentralizedBudget, 'N2')
								 + ' INR.';
							
							SELECT @Status AS [Status] ,@Message as [Message]
							Return;
						END
					BEGIN TRANSACTION
						INSERT INTO TrnMissionOneClickBudgetAllocation (
							AcademicYearId ,SchemeTypeId ,SchemeId ,DistrictId ,OfficeTypeId
							,TotalEligibleStudents ,TotalBudgetAsPerEligiblity  ,TotalBudgetAlreadyAlloted ,TotalBudgetRequested
							,IsActive ,BudgetRequestStatus ,RequestedByOfficeCode ,RequestedOn ,RequestedByIP,RequestedByLoginId
							,RequestedVerifyByOfficeCode, RequestedVerifyOn, RequestedVerifyByIP, VerificationRemark
						)
						VALUES (
							@AcademicYearId ,@SchemeTypeId ,@SchemeId ,@DistrictId ,@OfficeTypeId
							,@TotalEligibleStudents ,@TotalBudgetAsPerEligiblity  ,@TotalBudgetAlreadyAlloted ,@TotalBudgetRequested
							,1 ,2  -- Budget Status Verified
							,@RequestedByOfficeCode ,GETDATE() ,@RequestedByIP, @RequestedByLoginId
							,@RequestedByOfficeCode, GETDATE(), @RequestedByIP, ''
						)

						SET @Status = 'Ok';
						SET @Message = 'New Budget Request Successfully Registered!';
					COMMIT;
					SELECT @Status AS [Status] ,@Message as [Message]
					Return;
				END
			END

			-- ============= START CWSN DISTRICT LEVEL (OfficeTypeLevelId = 3): centralized budget check + auto verify (Kapil, 2026-12) =============
			IF(@SchemeTypeId = 2)
			BEGIN
				DECLARE @CWSNSchemeCode VARCHAR(50) = '', @CWSNAvailableBudget DECIMAL(18,2) = 0;
				SELECT @CWSNSchemeCode = SS.SpecialSchemeCode FROM MstSSSpecialScheme SS WITH(NOLOCK) WHERE SS.SpecialSchemeId = @SchemeId;

				IF(@CWSNSchemeCode IN ('CWSN9TO12', 'CWSN1TO8') AND @OfficeTypeLevelId = 3)
				BEGIN
					SET @CWSNAvailableBudget = [dbo].[Fn_TrnMissionOneClick_GetCurrentlyAvailableBudget](@AcademicYearId, @SchemeTypeId, @SchemeId);

					IF(@CWSNAvailableBudget <= 0)
					BEGIN
						SET @Status = 'Error';
						SET @Message = 'Centralized budget is not available for this scheme. Please contact Head Office.';
						SELECT @Status AS [Status], @Message AS [Message];
						RETURN;
					END
					IF(@CWSNAvailableBudget < @TotalBudgetRequested)
					BEGIN
						SET @Status = 'Error';
						SET @Message = 'Insufficient centralized budget for this scheme. Requested: ' + FORMAT(@TotalBudgetRequested, 'N2')
							+ ' INR, Available: ' + FORMAT(@CWSNAvailableBudget, 'N2')
							+ ' INR. You can raise a request of up to ' + FORMAT(@CWSNAvailableBudget, 'N2') + ' INR.';
						SELECT @Status AS [Status], @Message AS [Message];
						RETURN;
					END

					BEGIN TRANSACTION
						INSERT INTO TrnMissionOneClickBudgetAllocation (
							AcademicYearId ,SchemeTypeId ,SchemeId ,DistrictId ,OfficeTypeId
							,TotalEligibleStudents ,TotalBudgetAsPerEligiblity ,TotalBudgetAlreadyAlloted ,TotalBudgetRequested
							,IsActive ,BudgetRequestStatus ,RequestedByOfficeCode ,RequestedOn ,RequestedByIP ,RequestedByLoginId
							,RequestedVerifyByOfficeCode ,RequestedVerifyOn ,RequestedVerifyByIP ,VerificationRemark
						)
						VALUES (
							@AcademicYearId ,@SchemeTypeId ,@SchemeId ,@DistrictId ,@OfficeTypeId
							,@TotalEligibleStudents ,@TotalBudgetAsPerEligiblity ,@TotalBudgetAlreadyAlloted ,@TotalBudgetRequested
							,1 ,2  -- Verified (auto, centralized budget available)
							,@RequestedByOfficeCode ,GETDATE() ,@RequestedByIP ,@RequestedByLoginId
							,@RequestedByOfficeCode ,GETDATE() ,@RequestedByIP ,''
						)
						SET @Status = 'Ok';
						SET @Message = 'New Budget Request Successfully Registered!';
					COMMIT;
					SELECT @Status AS [Status], @Message AS [Message];
					RETURN;
				END
			END
			-- ============= END CWSN DISTRICT LEVEL =============

			BEGIN TRANSACTION

					INSERT INTO TrnMissionOneClickBudgetAllocation (
						AcademicYearId ,SchemeTypeId ,SchemeId ,DistrictId ,OfficeTypeId
						,TotalEligibleStudents ,TotalBudgetAsPerEligiblity  ,TotalBudgetAlreadyAlloted ,TotalBudgetRequested
						,IsActive ,BudgetRequestStatus ,RequestedByOfficeCode ,RequestedOn ,RequestedByIP,RequestedByLoginId
					)
					VALUES (
						@AcademicYearId ,@SchemeTypeId ,@SchemeId ,@DistrictId ,@OfficeTypeId
						,@TotalEligibleStudents ,@TotalBudgetAsPerEligiblity  ,@TotalBudgetAlreadyAlloted ,@TotalBudgetRequested
						,1 ,1 ,@RequestedByOfficeCode ,GETDATE() ,@RequestedByIP, @RequestedByLoginId
					)

				SET @Status = 'Ok';
				SET @Message = 'New Budget Request Successfully Registered!';

			COMMIT;
	END TRY
	BEGIN CATCH
		IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;  -- Kapil, 30-11-2026
		SET @Status = 'Error';
		SET @Message = ERROR_MESSAGE();
	END CATCH
	END
	SELECT @Status AS [Status] ,@Message as [Message]
END
