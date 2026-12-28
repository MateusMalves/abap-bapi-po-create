*&---------------------------------------------------------------------*
*& Class ZCL_MM_PO_CREATE_SERVICE
*&---------------------------------------------------------------------*
*& Orchestration: validate -> test-run -> create -> commit or
*& rollback. This sequence is the whole point of the project.
*&
*& 1. Validate locally. A structurally impossible request never
*&    reaches the BAPI.
*& 2. Always test-run first, even when the caller asked to
*&    create. BAPI_PO_CREATE1 with TESTRUN = 'X' runs the
*&    standard checks against customizing and master data and
*&    persists nothing, so a rejection costs no LUW cleanup
*&    and the caller sees the standard's own messages.
*& 3. Create for real only after a clean test-run, and only in
*&    create mode. Test-only mode stops after step 2.
*& 4. Read BAPIRET2, never sy-subrc. Error or abort in the
*&    return table means BAPI_TRANSACTION_ROLLBACK and no
*&    commit - a blind COMMIT here is how half-created
*&    documents are born. Warnings do not block the commit,
*&    but they travel back in the outcome for the caller to
*&    show; swallowing them would hide standard behaviour.
*& 5. Fail closed on a "successful" create with no PO number:
*&    no document number, no commit.
*&
*& Idempotency, stated plainly: BAPI_PO_CREATE1 has no
*& idempotency key. Calling create twice creates two purchase
*& orders. This service does not pretend otherwise - the
*& test-run-first flow and the explicit mode are the guard
*& rails available at this layer; deduplication against an
*& external reference belongs to the caller/process design
*& (check-before-create in a real system), documented in the
*& README instead of faked here.
*&---------------------------------------------------------------------*
CLASS zcl_mm_po_create_service DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    CONSTANTS co_mode_test_only TYPE c LENGTH 1 VALUE 'T'.
    CONSTANTS co_mode_create    TYPE c LENGTH 1 VALUE 'C'.

    CONSTANTS co_status_validation_failed TYPE string
      VALUE 'VALIDATION_FAILED'.
    CONSTANTS co_status_testrun_failed TYPE string
      VALUE 'TESTRUN_FAILED'.
    CONSTANTS co_status_testrun_ok TYPE string
      VALUE 'TESTRUN_OK'.
    CONSTANTS co_status_create_failed TYPE string
      VALUE 'CREATE_FAILED'.
    CONSTANTS co_status_commit_failed TYPE string
      VALUE 'COMMIT_FAILED'.
    CONSTANTS co_status_created TYPE string
      VALUE 'CREATED'.

    TYPES: BEGIN OF ty_outcome,
             status            TYPE string,
             po_number         TYPE string,
             validation_errors
               TYPE zcl_mm_po_create_validator=>ty_errors,
             returns
               TYPE zif_mm_po_bapi_gateway=>ty_returns,
             verdict
               TYPE zcl_mm_bapiret2_interpreter=>ty_verdict,
           END OF ty_outcome.

    METHODS constructor
      IMPORTING
        io_gateway TYPE REF TO zif_mm_po_bapi_gateway.

    METHODS run
      IMPORTING
        is_request       TYPE zcl_mm_po_create_validator=>ty_request
        iv_mode          TYPE c
      RETURNING
        VALUE(rs_outcome) TYPE ty_outcome.

  PRIVATE SECTION.
    DATA mo_gateway TYPE REF TO zif_mm_po_bapi_gateway.
    DATA mo_interpreter TYPE REF TO zcl_mm_bapiret2_interpreter.

ENDCLASS.


CLASS zcl_mm_po_create_service IMPLEMENTATION.

  METHOD constructor.
    mo_gateway = io_gateway.
    mo_interpreter = NEW zcl_mm_bapiret2_interpreter( ).
  ENDMETHOD.

  METHOD run.
    " Step 1: local validation. No BAPI call on a bad request.
    rs_outcome-validation_errors =
      NEW zcl_mm_po_create_validator( )->validate( is_request ).
    IF rs_outcome-validation_errors IS NOT INITIAL.
      rs_outcome-status = co_status_validation_failed.
      RETURN.
    ENDIF.

    DATA(ls_payload) =
      NEW zcl_mm_po_create_mapper( )->map( is_request ).

    " Step 2: test-run inside the standard, always.
    DATA(ls_test) = mo_gateway->create_po(
      is_payload = ls_payload
      iv_testrun = abap_true ).
    rs_outcome-returns = ls_test-returns.
    rs_outcome-verdict =
      mo_interpreter->interpret( ls_test-returns ).

    IF rs_outcome-verdict-has_error = abap_true.
      " Nothing was persisted by a test-run, but roll back
      " anyway: the LUW may hold buffered data from the checks,
      " and leaving it for the next call to commit by accident
      " is exactly the failure this flow exists to prevent.
      mo_gateway->rollback( ).
      rs_outcome-status = co_status_testrun_failed.
      RETURN.
    ENDIF.

    IF iv_mode <> co_mode_create.
      mo_gateway->rollback( ).
      rs_outcome-status = co_status_testrun_ok.
      RETURN.
    ENDIF.

    " Step 3: real creation, only after a clean test-run.
    DATA(ls_created) = mo_gateway->create_po(
      is_payload = ls_payload
      iv_testrun = abap_false ).
    rs_outcome-returns = ls_created-returns.
    rs_outcome-verdict =
      mo_interpreter->interpret( ls_created-returns ).

    IF rs_outcome-verdict-has_error = abap_true
       OR ls_created-po_number IS INITIAL.
      mo_gateway->rollback( ).
      rs_outcome-status = co_status_create_failed.
      RETURN.
    ENDIF.

    " Step 4: explicit commit, waited on, and its own return
    " table read with the same interpreter. A failed commit
    " is reported as its own status, not folded into success.
    DATA(lt_commit) = mo_gateway->commit( ).
    DATA(ls_commit_verdict) =
      mo_interpreter->interpret( lt_commit ).
    IF ls_commit_verdict-has_error = abap_true.
      APPEND LINES OF lt_commit TO rs_outcome-returns.
      rs_outcome-verdict = ls_commit_verdict.
      rs_outcome-status = co_status_commit_failed.
      RETURN.
    ENDIF.

    rs_outcome-po_number = ls_created-po_number.
    rs_outcome-status = co_status_created.
  ENDMETHOD.

ENDCLASS.
