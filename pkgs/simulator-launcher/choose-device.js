function run(argv) {
  const choices = JSON.parse(argv[0]);
  const app = Application.currentApplication();
  app.includeStandardAdditions = true;
  if (choices.length === 0) {
    app.displayAlert("利用できるiOSシミュレーターがありません", {
      message: "Xcodeでシミュレーターを作成してから開いてください。"
    });
    return "";
  }
  const labels = choices.map(choice => choice.label);
  const selected = app.chooseFromList(labels, {
    withTitle: "Simulator (Slim)",
    withPrompt: "起動するシミュレーターを選んでください。",
    okButtonName: "起動",
    cancelButtonName: "キャンセル"
  });
  return selected ? choices[labels.indexOf(selected[0])].id : "";
}
