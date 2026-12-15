# frozen_string_literal: true

Rails.application.routes.draw do
  get 'my-work',       to: 'my_work#show', as: 'my_work', defaults: { view: 'today' }
  get 'my-work/:view', to: 'my_work#show', as: 'my_work_view', constraints: { view: /today|inbox|week|waiting|all|done|time/ }

  post   'my-work/tasks',                to: 'my_work_personal_tasks#create',     as: 'my_work_tasks'
  patch  'my-work/tasks/:id',            to: 'my_work_personal_tasks#update',     as: 'my_work_task', constraints: { id: /\d+/ }
  delete 'my-work/tasks/:id',            to: 'my_work_personal_tasks#destroy',    constraints: { id: /\d+/ }
  post   'my-work/tasks/:id/complete',   to: 'my_work_personal_tasks#complete',   as: 'complete_my_work_task', constraints: { id: /\d+/ }
  post   'my-work/tasks/:id/uncomplete', to: 'my_work_personal_tasks#uncomplete', as: 'uncomplete_my_work_task', constraints: { id: /\d+/ }
  get    'my-work/tasks/:id/convert',    to: 'my_work_personal_tasks#convert_form', as: 'convert_my_work_task', constraints: { id: /\d+/ }
  post   'my-work/tasks/:id/convert',    to: 'my_work_personal_tasks#convert',    constraints: { id: /\d+/ }

  scope 'my-work/tasks/:id/checklist', constraints: { id: /\d+/ } do
    get    '',          to: 'my_work_task_checklists#show',    as: 'my_work_task_checklist'
    post   '',          to: 'my_work_task_checklists#create'
    post   'reorder',   to: 'my_work_task_checklists#reorder', as: 'reorder_my_work_task_checklist'
    patch  ':item_id',  to: 'my_work_task_checklists#update',  as: 'my_work_task_checklist_item', constraints: { item_id: /\d+/ }
    delete ':item_id',  to: 'my_work_task_checklists#destroy', constraints: { item_id: /\d+/ }
  end

  patch  'my-work/order', to: 'my_work_orders#update', as: 'my_work_order'
  delete 'my-work/order', to: 'my_work_orders#destroy'

  get 'my-work/search', to: 'my_work_search#index', as: 'my_work_search'

  get   'my-work/calendar',       to: 'my_work_calendar_layers#show',   as: 'my_work_calendar'
  patch 'my-work/calendar-layer', to: 'my_work_calendar_layers#update', as: 'my_work_calendar_layer'

  patch 'my-work/issues/plan',              to: 'my_work_issue_plans#bulk',     as: 'bulk_plan_my_work_issues'
  patch 'my-work/issues/:issue_id/plan',     to: 'my_work_issue_plans#update',   as: 'plan_my_work_issue',     constraints: { issue_id: /\d+/ }
  post  'my-work/issues/:issue_id/complete', to: 'my_work_issue_plans#complete', as: 'complete_my_work_issue', constraints: { issue_id: /\d+/ }

  post   'my-work/timer/start',        to: 'my_work_timers#start',         as: 'my_work_timer_start'
  post   'my-work/timer/stop',         to: 'my_work_timers#stop',          as: 'my_work_timer_stop'
  post   'my-work/time/log',           to: 'my_work_time_entries#create',  as: 'my_work_time_log'
  get    'my-work/time/targets',       to: 'my_work_time_entries#targets', as: 'my_work_time_targets'
  get    'my-work/time/row',           to: 'my_work_time_entries#row',     as: 'my_work_time_row'
  patch  'my-work/time/segments/:id',  to: 'my_work_time_segments#update', as: 'my_work_time_segment', constraints: { id: /\d+/ }
  delete 'my-work/time/segments',      to: 'my_work_time_segments#destroy', as: 'my_work_time_segments'
end
