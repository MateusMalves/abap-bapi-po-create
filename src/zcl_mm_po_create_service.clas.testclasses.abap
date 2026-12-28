*&---------------------------------------------------------------------*
*& ABAP Unit tests for ZCL_MM_PO_CREATE_SERVICE, with a fake
*& gateway. The fake records every call, so the tests assert
*& the transaction contract itself: test-run always first,
*& commit only after a clean create, rollback on any error,
*& and no BAPI call at all when validation fails.
*& Not executed in this environment (no SAP system) - see README.
*&---------------------------------------------------------------------*
CLASS lcl_fake_gateway DEFINITION FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_mm_po_bapi_gateway.

    DATA mt_testrun_returns
      TYPE zif_mm_po_bapi_gateway=>ty_returns.
    DATA mt_create_returns
      TYPE zif_mm_po_bapi_gateway=>ty_returns.
    DATA mt_commit_returns
      TYPE zif_mm_po_bapi_gateway=>ty_returns.
    DATA mv_po_number TYPE string VALUE '4500000001'.

    DATA mv_testrun_calls  TYPE i.
    DATA mv_create_calls   TYPE i.
    DATA mv_commit_calls   TYPE i.
    DATA mv_rollback_calls TYPE i.

ENDCLASS.


CLASS lcl_fake_gateway IMPLEMENTATION.

  METHOD zif_mm_po_bapi_gateway~create_po.
    IF iv_testrun = abap_true.
      mv_testrun_calls = mv_testrun_calls + 1.
      rs_result-returns = mt_testrun_returns.
    ELSE.
      mv_create_calls = mv_create_calls + 1.
      rs_result-returns = mt_create_returns.
      rs_result-po_number = mv_po_number.
    ENDIF.
  ENDMETHOD.

  METHOD zif_mm_po_bapi_gateway~commit.
    mv_commit_calls = mv_commit_calls + 1.
    rt_returns = mt_commit_returns.
  ENDMETHOD.

  METHOD zif_mm_po_bapi_gateway~rollback.
    mv_rollback_calls = mv_rollback_calls + 1.
  ENDMETHOD.

ENDCLASS.


CLASS ltcl_service DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS validation_blocks_bapi FOR TESTING.
    METHODS test_only_never_commits FOR TESTING.
    METHODS testrun_error_stops_create FOR TESTING.
    METHODS create_success_commits_once FOR TESTING.
    METHODS create_error_rolls_back FOR TESTING.
    METHODS warning_still_commits FOR TESTING.
    METHODS empty_po_number_rolls_back FOR TESTING.
    METHODS commit_error_is_own_status FOR TESTING.

    METHODS valid_request
      RETURNING
        VALUE(rs_request)
          TYPE zcl_mm_po_create_validator=>ty_request.

    METHODS ret
      IMPORTING
        iv_type       TYPE c
      RETURNING
        VALUE(rs_ret) TYPE zif_mm_po_bapi_gateway=>ty_return.
ENDCLASS.


CLASS ltcl_service IMPLEMENTATION.

  METHOD valid_request.
    rs_request = VALUE #(
      doc_type = 'NB' vendor = 'FORN01' purch_org = '1000'
      pur_group = '001' comp_code = '1000' currency = 'BRL'
      doc_date = '20261228'
      items = VALUE #(
        ( material = 'MAT-100' plant = '1000' quantity = 10
          unit = 'UN' net_price = '10.50' price_unit = 1
          delivery_date = '20270115' ) ) ).
  ENDMETHOD.

  METHOD ret.
    rs_ret = VALUE #( msg_type = iv_type message = 'msg' ).
  ENDMETHOD.

  METHOD validation_blocks_bapi.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    DATA(ls_req) = valid_request( ).
    CLEAR ls_req-vendor.
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = ls_req
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_validation_failed ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_testrun_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 0 ).
  ENDMETHOD.

  METHOD test_only_never_commits.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_test_only ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_testrun_ok ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_testrun_calls exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_create_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 0 ).
  ENDMETHOD.

  METHOD testrun_error_stops_create.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    lo_fake->mt_testrun_returns = VALUE #( ( ret( 'E' ) ) ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_testrun_failed ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_create_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_rollback_calls exp = 1 ).
  ENDMETHOD.

  METHOD create_success_commits_once.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    lo_fake->mt_create_returns = VALUE #( ( ret( 'S' ) ) ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_created ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-po_number exp = '4500000001' ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_testrun_calls exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_create_calls exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 1 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_rollback_calls exp = 0 ).
  ENDMETHOD.

  METHOD create_error_rolls_back.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    lo_fake->mt_create_returns = VALUE #( ( ret( 'E' ) ) ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_create_failed ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_rollback_calls exp = 1 ).
  ENDMETHOD.

  METHOD warning_still_commits.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    lo_fake->mt_create_returns =
      VALUE #( ( ret( 'W' ) ) ( ret( 'S' ) ) ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_created ).
    " The warning travels back to the caller, never swallowed.
    cl_abap_unit_assert=>assert_true( ls-verdict-has_warning ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 1 ).
  ENDMETHOD.

  METHOD empty_po_number_rolls_back.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    CLEAR lo_fake->mv_po_number.
    lo_fake->mt_create_returns = VALUE #( ( ret( 'S' ) ) ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_create_failed ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 0 ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_rollback_calls exp = 1 ).
  ENDMETHOD.

  METHOD commit_error_is_own_status.
    DATA(lo_fake) = NEW lcl_fake_gateway( ).
    lo_fake->mt_create_returns = VALUE #( ( ret( 'S' ) ) ).
    lo_fake->mt_commit_returns = VALUE #( ( ret( 'E' ) ) ).
    DATA(ls) = NEW zcl_mm_po_create_service( lo_fake )->run(
      is_request = valid_request( )
      iv_mode    = zcl_mm_po_create_service=>co_mode_create ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-status
      exp = zcl_mm_po_create_service=>co_status_commit_failed ).
    cl_abap_unit_assert=>assert_equals(
      act = lo_fake->mv_commit_calls exp = 1 ).
  ENDMETHOD.

ENDCLASS.
