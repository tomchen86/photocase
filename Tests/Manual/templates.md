# Manual checks: templates

Steps for the requirement of `docs/specs/templates/spec.md` that is marked `(manual)`. An agent can do all of them but the last. `Tests/Manual/browse.md` says what is needed before, how to build and install the app, and how fingers are played and recorded. Keep the recordings and the screenshots outside the repository, and name them in the PR.

Make a library with tags, a new folder with one photo, and a template file, outside every cloud drive:

```
swift Tests/Manual/make-library.swift <folder>/tagged 20 tags
mkdir <folder>/new && cp "$(find <folder>/tagged -name '*.jpg' | head -1)" <folder>/new/
printf '%s' '{"tagList": {"categories": [{"name": "地點", "tags": ["京都"]}]}, "rules": {"folderRule": "{yyyy}", "agentInstructions": "同一趟旅行放在一起。"}}' > <folder>/旅行.json
printf 'not json' > <folder>/壞的.json
```

In a simulator, copy all of it to On My iPhone, as step 4 of `Tests/Manual/browse.md` does with the libraries: the picker opens there.

## TEMPLATES-8.1 Files come and go in the ways of the system

On a Mac, an iPhone, and an iPad:

| Do | See |
|---|---|
| choose the folder `new`, and agree | a short question without a template, whose text can be read to its end, and then the photo |
| open `所有標籤` there (TEMPLATES-10.1) | what tags are for, the buttons for a tag and a category, and the templates, each with its categories, with `匯入範本檔…` below them, which opens the system's panel for a file. None is cut off that cannot be scrolled to |
| in `範本` choose `匯入範本檔…`, and `壞的.json` | the text about it |
| the same with `旅行.json`, and `加入分類和標籤` | the library has `地點` with `京都`, and what tags are for is gone |
| open `tagged`, and in `範本` choose `把這個照片庫存成範本…` | the name of the library, the text about what goes into it with `分級 › 限制級`, and the field above the keyboard |
| save it, and choose `分享範本檔` for it | the question with `分級 › 限制級`, and then the share sheet with a file `tagged.json`, and on the Mac also a way to save it |
| save the file, and compare it with `_photocase/templates/tagged.json` | the same bytes |
| in `範本` rename `tagged` to `出遊` (TEMPLATES-9.1) | the field above the keyboard with `tagged` in it, and then `出遊` in the menu |
| delete `出遊` there | the question, whose button is red, and the menu has it no more. Neither line is there for `生活照片` |
| in `範本` choose `匯入範本檔…`, and `旅行.json` | the question with the rules that would change and all of `同一趟旅行放在一起。`, both buttons and the one that cancels, and Esc cancels on a Mac |
| the same with the largest text size (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`) | every text can be read to its end, and every button is in sight or can be scrolled to |
| read `XCUIApplication.debugDescription` with the question open, and with the `所有標籤` of `new` before it has a tag | a name for each button, and there for each template |
| on the Mac, do the first four with the keyboard alone | the focus goes to each button, template, and field |

For a person: send a template from one iPhone to another with AirDrop, and import it there.
