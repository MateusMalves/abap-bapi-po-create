*&---------------------------------------------------------------------*
*& Report ZMM_PO_CREATE_BAPI
*&---------------------------------------------------------------------*
*& Thin front-end over ZCL_MM_PO_CREATE_SERVICE: one purchase
*& order, one item, from the selection screen. Test-only is the
*& default and creating for real asks for confirmation first -
*& the safe path is the path of least resistance. Every rule
*& (validation, test-run first, BAPIRET2 reading, commit /
*& rollback) lives in the service, where ABAP Unit reaches it;
*& this report only collects input and shows the outcome.
*&---------------------------------------------------------------------*
REPORT zmm_po_create_bapi.

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-001.
  PARAMETERS p_vendor TYPE string OBLIGATORY.
  PARAMETERS p_porg   TYPE string OBLIGATORY DEFAULT '1000'.
  PARAMETERS p_pgrp   TYPE string OBLIGATORY DEFAULT '001'.
  PARAMETERS p_ccode  TYPE string OBLIGATORY DEFAULT '1000'.
  PARAMETERS p_curr   TYPE string OBLIGATORY DEFAULT 'BRL'.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE TEXT-002.
  PARAMETERS p_mat   TYPE string OBLIGATORY.
  PARAMETERS p_plant TYPE string OBLIGATORY DEFAULT '1000'.
  PARAMETERS p_qty   TYPE p LENGTH 8 DECIMALS 3 OBLIGATORY.
  PARAMETERS p_unit  TYPE string OBLIGATORY DEFAULT 'UN'.
  PARAMETERS p_price TYPE p LENGTH 8 DECIMALS 2 OBLIGATORY.
  PARAMETERS p_deliv TYPE d OBLIGATORY.
SELECTION-SCREEN END OF BLOCK b2.

SELECTION-SCREEN BEGIN OF BLOCK b3 WITH FRAME TITLE TEXT-003.
  " Default ON: a test-run persists nothing. Unchecking is the
  " deliberate act, and it still goes through a test-run first
  " inside the service before anything is created.
  PARAMETERS p_test TYPE abap_bool AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN END OF BLOCK b3.

START-OF-SELECTION.
  PERFORM run.

FORM run.
  DATA(ls_request) = VALUE zcl_mm_po_create_validator=>ty_request(
    doc_type = 'NB'
    vendor = p_vendor purch_org = p_porg pur_group = p_pgrp
    comp_code = p_ccode currency = p_curr
    doc_date = sy-datum
    items = VALUE #(
      ( material = p_mat plant = p_plant quantity = p_qty
        unit = p_unit net_price = p_price price_unit = 1
        delivery_date = p_deliv ) ) ).

  DATA(lv_mode) = COND c(
    WHEN p_test = abap_true
    THEN zcl_mm_po_create_service=>co_mode_test_only
    ELSE zcl_mm_po_create_service=>co_mode_create ).

  IF lv_mode = zcl_mm_po_create_service=>co_mode_create.
    DATA(lv_answer) = space.
    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar       = 'Create purchase order'
        text_question  = 'Test-run first, then create and commit?'
        text_button_1  = 'Create'
        text_button_2  = 'Cancel'
      IMPORTING
        answer         = lv_answer
      EXCEPTIONS
        text_not_found = 1
        OTHERS         = 2.
    IF sy-subrc <> 0 OR lv_answer <> '1'.
      MESSAGE 'Cancelled - nothing was called' TYPE 'S'.
      RETURN.
    ENDIF.
  ENDIF.

  DATA(lo_service) = NEW zcl_mm_po_create_service(
    NEW zcl_mm_po_bapi_gateway( ) ).
  DATA(ls_outcome) = lo_service->run(
    is_request = ls_request
    iv_mode    = lv_mode ).

  CASE ls_outcome-status.
    WHEN zcl_mm_po_create_service=>co_status_created.
      MESSAGE |Purchase order { ls_outcome-po_number } created|
        TYPE 'S'.
    WHEN zcl_mm_po_create_service=>co_status_testrun_ok.
      MESSAGE 'Test-run OK - nothing was created' TYPE 'S'.
    WHEN zcl_mm_po_create_service=>co_status_validation_failed.
      MESSAGE 'Validation failed - BAPI was not called'
        TYPE 'E' DISPLAY LIKE 'S'.
      PERFORM display_validation USING ls_outcome.
      RETURN.
    WHEN OTHERS.
      MESSAGE |{ ls_outcome-status }: |
           && |{ ls_outcome-verdict-first_error_message }|
        TYPE 'E' DISPLAY LIKE 'S'.
  ENDCASE.

  IF ls_outcome-returns IS NOT INITIAL.
    PERFORM display_returns USING ls_outcome.
  ENDIF.
ENDFORM.

FORM display_validation
  USING is_outcome TYPE zcl_mm_po_create_service=>ty_outcome.
  DATA(lt_copy) = is_outcome-validation_errors.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = DATA(lo_alv)
        CHANGING
          t_table      = lt_copy ).
      lo_alv->display( ).
    CATCH cx_salv_msg.
      LOOP AT lt_copy INTO DATA(ls_error).
        WRITE: / ls_error-field, ls_error-code, ls_error-message.
      ENDLOOP.
  ENDTRY.
ENDFORM.

FORM display_returns
  USING is_outcome TYPE zcl_mm_po_create_service=>ty_outcome.
  DATA(lt_copy) = is_outcome-returns.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = DATA(lo_alv)
        CHANGING
          t_table      = lt_copy ).
      lo_alv->display( ).
    CATCH cx_salv_msg.
      LOOP AT lt_copy INTO DATA(ls_return).
        WRITE: / ls_return-msg_type, ls_return-message.
      ENDLOOP.
  ENDTRY.
ENDFORM.
